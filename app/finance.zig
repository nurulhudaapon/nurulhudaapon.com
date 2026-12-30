pub const accounts = @import("finance/accounts.zig");
pub const allocations = @import("finance/allocations.zig");
pub const classes = @import("finance/classes.zig");
pub const concentration = @import("finance/concentration.zig");
pub const format = @import("finance/format.zig");
pub const fx = @import("finance/fx.zig");
pub const history = @import("finance/history.zig");
pub const holdings = @import("finance/holdings.zig");
pub const ibkr = @import("finance/ibkr.zig");
pub const invest = @import("finance/invest.zig");
pub const portfolio = @import("finance/portfolio.zig");
pub const zakat = @import("finance/zakat.zig");

const zx = @import("zx");
const std = @import("std");

/// After any finance write: snapshot net worth and drop cached finance views.
pub fn changed() void {
    history.record() catch |err| std.log.warn("finance: record history failed: {any}", .{err});
    _ = zx.cache.components().deletePrefix("finance_") catch 0;
}

/// Refreshes FX rates and pulls the IBKR Flex report.
pub fn sync(arena: std.mem.Allocator, io: std.Io) !ibkr.Result {
    fx.refresh(arena, io);
    const result = try ibkr.sync(arena, io);
    changed();
    return result;
}
