const std = @import("std");
const tool = @import("../tool.zig");
const finance = @import("../../finance.zig");
const accounts = finance.accounts;
const fx = finance.fx;

const Context = tool.Context;
const Result = tool.Result;

pub const tools = [_]tool.Def{
    tool.def("finance_summary", .read, "Portfolio totals: net worth, cash, invested, FX (USD/BDT).", summary),
    tool.def("finance_history", .read, "Net worth over time (about 180 points), valued at current FX.", netWorth),
    tool.def("finance_options", .read, "Valid account types, asset classes, currencies and groups for account fields.", options),
    tool.def("list_finance_accounts", .read, "Broker/manual accounts with USD values and portfolio weight.", listAccounts),
    tool.def("get_finance_account", .read, "One account with its holdings, cash and balance history.", getAccount),
    tool.def("list_finance_holdings", .read, "Holdings sorted by market value (USD base). limit 1-200 (default 25).", listHoldings),
    tool.def("list_finance_allocations", .read, "Target vs actual asset-class allocation percentages.", listAllocations),
    tool.def("plan_investment", .read, "How to split new money (USD) across asset classes to move toward the targets, buys only.", planInvestment),
    tool.def("list_fx_rates", .read, "Stored FX rates (units per USD) including BDT and metals.", listRates),
    tool.def("list_zakat", .read, "Recorded zakat payments by year.", listZakat),
    tool.def("sync_finance", .write, "Refresh FX rates and pull the IBKR Flex report.", sync),
    tool.def("save_finance_account", .write, "Create a manual account (omit id) or edit one. Synced (broker) accounts only take " ++
        "asset_class, group, notes, stale and opened_on. Omitted fields keep their value.", saveAccount),
    tool.def("update_finance_balances", .write, "Set the current balance of manual accounts. Each update saves on its own.", updateBalances),
    tool.def("set_finance_account_class", .write, "Set an account's asset class.", setClass),
    tool.def("set_finance_account_stale", .write, "Mark an account stale (left out of totals) or active.", setStale),
    tool.def("delete_finance_account", .destructive, "Delete a manual account.", deleteAccount),
    tool.def("rename_finance_group", .write, "Rename an account group; an empty name ungroups its accounts.", renameGroup),
    tool.def("save_finance_allocation", .write, "Create (omit id) or edit an allocation target.", saveAllocation),
    tool.def("delete_finance_allocation", .destructive, "Delete an allocation target.", deleteAllocation),
    tool.def("set_fx_rate", .write, "Set a currency's rate manually, in units per 1 USD (not metals).", setRate),
    tool.def("sync_fx_rates", .write, "Fetch current FX and metal rates.", syncRates),
    tool.def("save_zakat", .write, "Record (omit id) or edit a zakat payment.", saveZakat),
    tool.def("delete_zakat", .destructive, "Delete a zakat payment.", deleteZakat),
};

fn summary(c: *Context) Result {
    return tool.ok(c, try finance.portfolio.summary(c.arena));
}

fn netWorth(c: *Context, args: struct {
    change_days: u32 = 30,

    pub const docs = .{ .change_days = "Points at least this many days old are marked past, for comparison" };
}) Result {
    return tool.ok(c, .{ .points = try finance.history.netWorth(c.arena, args.change_days) });
}

fn options(c: *Context) Result {
    return tool.ok(c, .{
        .account_types = try accounts.types(c.arena),
        .asset_classes = try finance.classes.list(c.arena),
        .currencies = try fx.currencies(c.arena),
        .groups = try accounts.groups(c.arena),
    });
}

const AccountOut = struct {
    id: i64,
    name: []const u8,
    broker: []const u8,
    institution: []const u8,
    group: []const u8,
    account_type: []const u8,
    asset_class: []const u8,
    currency: []const u8,
    cash: f64,
    net_liquidation: f64,
    value_usd: f64,
    cash_usd: f64,
    weight_pct: f64,
    stale: bool,
    liability: bool,
    synced_at: ?[]const u8,
    opened_on: ?[]const u8,
    notes: ?[]const u8,

    fn from(a: accounts.Account) AccountOut {
        return .{
            .id = a.id,
            .name = a.name,
            .broker = a.broker,
            .institution = a.institution,
            .group = a.group_name,
            .account_type = a.account_type,
            .asset_class = a.asset_class,
            .currency = a.currency,
            .cash = a.cash,
            .net_liquidation = a.net_liquidation,
            .value_usd = a.value_usd,
            .cash_usd = a.cash_usd,
            .weight_pct = a.weight_pct,
            .stale = a.stale != 0,
            .liability = a.liability != 0,
            .synced_at = a.synced_at,
            .opened_on = a.opened_on,
            .notes = a.notes,
        };
    }
};

fn listAccounts(c: *Context) Result {
    const all = try accounts.list(c.arena);
    const out = try c.arena.alloc(AccountOut, all.len);
    for (all, out) |a, *o| o.* = .from(a);
    return tool.ok(c, .{ .accounts = out });
}

const Id = struct { id: i64 };

fn getAccount(c: *Context, args: Id) Result {
    const a = try accounts.get(c.arena, args.id) orelse return tool.fail(c, "Account not found");
    return tool.ok(c, .{
        .account = AccountOut.from(a),
        .holdings = try finance.holdings.forAccount(c.arena, a.id),
        .cash = try finance.holdings.cashForAccount(c.arena, a.id),
        .history = try finance.history.balances(c.arena, a.id, 60),
    });
}

fn listHoldings(c: *Context, args: struct { limit: i64 = 25 }) Result {
    const limit: usize = @intCast(std.math.clamp(args.limit, 1, 200));
    return tool.ok(c, .{ .holdings = try finance.holdings.list(c.arena, limit), .limit = limit });
}

fn listAllocations(c: *Context) Result {
    return tool.ok(c, .{
        .allocations = try finance.allocations.actuals(c.arena),
        .targets = try finance.allocations.targets(c.arena),
    });
}

fn planInvestment(c: *Context, args: struct { amount: f64 }) Result {
    if (!(args.amount >= 0.01 and args.amount <= 1e12)) return tool.fail(c, "amount must be above zero.");
    const actuals = try finance.allocations.actuals(c.arena);
    const targets = try finance.allocations.targets(c.arena);
    return tool.ok(c, .{ .buys = try finance.invest.split(c.arena, actuals, targets, args.amount) });
}

fn listRates(c: *Context) Result {
    return tool.ok(c, .{ .rates = try fx.rates(c.arena), .base = "USD" });
}

fn listZakat(c: *Context) Result {
    return tool.ok(c, .{
        .entries = try finance.zakat.list(c.arena),
        .gold_nisab_grams = finance.zakat.gold_nisab_grams,
    });
}

fn sync(c: *Context) Result {
    const result = finance.sync(c.arena, c.io) catch |err| return switch (err) {
        error.NotConfigured => tool.fail(c, "Add the IBKR Flex token and query id in settings first."),
        error.StatementPending => tool.fail(c, "IBKR is still preparing the report. Try again in a minute."),
        error.EmptyReport => tool.fail(c, "IBKR returned an empty report."),
        error.SendFailed, error.StatementFailed => tool.fail(c, "IBKR refused the request. Check the Flex token and query id."),
        else => err,
    };
    return tool.ok(c, result);
}

const AccountIn = struct {
    id: i64 = 0,
    name: ?[]const u8 = null,
    institution: ?[]const u8 = null,
    account_type: ?[]const u8 = null,
    asset_class: ?[]const u8 = null,
    currency: ?[]const u8 = null,
    balance: ?f64 = null,
    notes: ?[]const u8 = null,
    stale: ?bool = null,
    group: ?[]const u8 = null,
    opened_on: ?[]const u8 = null,

    pub const docs = .{
        .id = "Account to edit; omit to create a manual account",
        .account_type = "An id from finance_options",
        .asset_class = "A name from finance_options",
        .balance = "Current value in the account's currency; negative not allowed (liability types count against net worth)",
        .group = "Group name; empty for none. A new name creates the group",
        .opened_on = "YYYY-MM-DD, or empty",
    };
};

fn saveAccount(c: *Context, args: AccountIn) Result {
    const base: accounts.Input = if (args.id == 0) .{
        .id = 0,
        .name = "",
        .institution = "",
        .account_type = "",
        .asset_class = "",
        .currency = "USD",
        .balance = 0,
        .notes = "",
    } else blk: {
        const a = try accounts.get(c.arena, args.id) orelse return tool.fail(c, "Account not found");
        break :blk .{
            .id = a.id,
            .name = a.name,
            .institution = a.institution,
            .account_type = a.account_type,
            .asset_class = a.asset_class,
            .currency = a.currency,
            .balance = a.net_liquidation,
            .notes = a.notes orelse "",
            .stale = a.stale != 0,
            .group_name = a.group_name,
            .opened_on = a.opened_on orelse "",
        };
    };
    const id = accounts.save(c.arena, c.io, .{
        .id = base.id,
        .name = args.name orelse base.name,
        .institution = args.institution orelse base.institution,
        .account_type = args.account_type orelse base.account_type,
        .asset_class = args.asset_class orelse base.asset_class,
        .currency = args.currency orelse base.currency,
        .balance = args.balance orelse base.balance,
        .notes = args.notes orelse base.notes,
        .stale = args.stale orelse base.stale,
        .group_name = args.group orelse base.group_name,
        .opened_on = args.opened_on orelse base.opened_on,
    }) catch |err| return switch (err) {
        error.InvalidName => tool.fail(c, "Name, account type, asset class, and a supported currency are required (see finance_options)."),
        else => err,
    };
    finance.changed();
    return getAccount(c, .{ .id = id });
}

const Balance = struct { id: i64, balance: f64 };

fn updateBalances(c: *Context, args: struct { updates: []const Balance }) Result {
    const Outcome = struct { id: i64, saved: bool, @"error": ?[]const u8 = null };
    const out = try c.arena.alloc(Outcome, args.updates.len);
    var saved: usize = 0;
    for (args.updates, out) |u, *o| {
        o.* = .{ .id = u.id, .saved = true };
        accounts.updateBalance(c.arena, c.io, u.id, u.balance) catch |err| {
            o.saved = false;
            o.@"error" = switch (err) {
                error.InvalidAmount => "Enter a balance of zero or more.",
                error.AccountMissing => "Account is gone or not manual.",
                else => @errorName(err),
            };
            continue;
        };
        saved += 1;
    }
    if (saved > 0) finance.changed();
    return tool.ok(c, .{ .saved = saved, .results = out });
}

fn setClass(c: *Context, args: struct { id: i64, asset_class: []const u8 }) Result {
    accounts.setAssetClass(c.arena, args.id, args.asset_class) catch |err| return switch (err) {
        error.InvalidName => tool.fail(c, "Pick an asset class from finance_options."),
        else => err,
    };
    finance.changed();
    return getAccount(c, .{ .id = args.id });
}

fn setStale(c: *Context, args: struct { id: i64, stale: bool }) Result {
    try accounts.setStale(args.id, args.stale);
    finance.changed();
    return getAccount(c, .{ .id = args.id });
}

fn deleteAccount(c: *Context, args: Id) Result {
    try accounts.deleteManual(args.id);
    finance.changed();
    return tool.ok(c, .{ .id = args.id, .deleted = true });
}

fn renameGroup(c: *Context, args: struct { from: []const u8, to: []const u8 }) Result {
    try accounts.renameGroup(args.from, std.mem.trim(u8, args.to, " \t\r\n"));
    finance.changed();
    return tool.ok(c, .{ .groups = try accounts.groups(c.arena) });
}

fn saveAllocation(c: *Context, args: struct {
    id: i64 = 0,
    name: []const u8,
    target_pct: f64,
    notes: []const u8 = "",

    pub const docs = .{ .name = "Asset class name", .target_pct = "Target share of the portfolio, 0-100" };
}) Result {
    try finance.allocations.save(c.arena, args.id, args.name, args.target_pct, std.mem.trim(u8, args.notes, " \t\r\n"));
    return listAllocations(c);
}

fn deleteAllocation(c: *Context, args: Id) Result {
    try finance.allocations.delete(args.id);
    return listAllocations(c);
}

fn setRate(c: *Context, args: struct { currency: []const u8, rate: f64 }) Result {
    fx.setRate(c.arena, c.io, std.mem.trim(u8, args.currency, " \t\r\n"), args.rate) catch |err| return switch (err) {
        error.InvalidCurrency => tool.fail(c, "USD and metals can't be set by hand."),
        error.InvalidRate => tool.fail(c, "rate must be above zero."),
        else => err,
    };
    return listRates(c);
}

fn syncRates(c: *Context) Result {
    try fx.sync(c.arena, c.io);
    return listRates(c);
}

fn saveZakat(c: *Context, args: struct {
    id: i64 = 0,
    year: i64,
    amount: f64,
    currency: []const u8 = "USD",
    paid_on: []const u8 = "",
    notes: []const u8 = "",

    pub const docs = .{ .paid_on = "YYYY-MM-DD, or empty" };
}) Result {
    try finance.zakat.save(c.arena, args.id, args.year, args.amount, args.currency, args.paid_on, args.notes);
    return listZakat(c);
}

fn deleteZakat(c: *Context, args: Id) Result {
    try finance.zakat.delete(args.id);
    return listZakat(c);
}
