const Line = @This();

const std = @import("std");
const zx = @import("zx");
const finance = @import("../../../finance.zig");
const view = @import("view.zig");

href: []const u8,
name: []const u8,
detail: []const u8,
amount: []const u8,
sub: []const u8,
stale: bool,

pub fn from(arena: zx.Allocator, a: finance.accounts.Account) Line {
    const stale = a.isStale();
    return .{
        .href = view.accountHref(arena, a.id),
        .name = a.name,
        .detail = arena.print("{s} · {s} · {s}{s}", .{
            if (a.institution.len > 0) a.institution else a.broker,
            a.type_label,
            a.asset_class,
            if (stale) " · stale (excluded)" else "",
        }) catch a.asset_class,
        .amount = finance.format.money(arena, a.net_liquidation, a.currency),
        .sub = accountSub(arena, a),
        .stale = stale,
    };
}

fn accountSub(arena: zx.Allocator, a: finance.accounts.Account) []const u8 {
    const usd = std.ascii.eqlIgnoreCase(a.currency, "USD");
    const value = finance.format.money(arena, a.value_usd, "USD");
    if (a.isStale()) return if (usd) "excluded" else arena.print("{s} · excluded", .{value}) catch "excluded";
    const pct = finance.format.pct(arena, a.weight_pct);
    if (a.cash_usd > 0.005) {
        const cash = finance.format.money(arena, a.cash, a.currency);
        if (usd) return arena.print("cash {s} · {s}", .{ cash, pct }) catch pct;
        return arena.print("cash {s} · {s} · {s}", .{ cash, value, pct }) catch pct;
    }
    if (usd) return pct;
    return arena.print("{s} · {s}", .{ value, pct }) catch pct;
}
