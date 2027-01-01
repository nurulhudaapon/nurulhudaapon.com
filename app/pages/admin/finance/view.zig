const std = @import("std");
const zx = @import("zx");
const finance = @import("../../../finance.zig");
const css = zx.style.css(@import("style.zig"));

pub fn accountHref(arena: std.mem.Allocator, id: i64) []const u8 {
    return arena.print("/admin/finance/accounts/{d}", .{id}) catch "/admin/finance/accounts";
}

pub fn editHref(arena: std.mem.Allocator, id: i64) []const u8 {
    return arena.print("/admin/finance/accounts/{d}/edit", .{id}) catch "/admin/finance/accounts";
}

pub fn signedMoney(arena: std.mem.Allocator, amount: f64, currency: []const u8) []const u8 {
    return arena.print("{s}{s}", .{ sign(amount), finance.format.money(arena, amount, currency) }) catch "";
}

pub fn signedPct(arena: std.mem.Allocator, value: f64) []const u8 {
    return arena.print("{s}{s}", .{ sign(value), finance.format.pct(arena, value) }) catch "";
}

fn sign(value: f64) []const u8 {
    return if (value >= 0) "+" else "";
}

pub fn accountCount(arena: std.mem.Allocator, n: anytype) []const u8 {
    return arena.print("{d} account{s}", .{ n, if (n == 1) "" else "s" }) catch "";
}

pub fn barWidth(arena: std.mem.Allocator, pct: f64) []const u8 {
    return arena.print("width:{d:.1}%", .{@max(0, @min(pct, 100))}) catch "width:0%";
}

pub fn holdingDetail(arena: std.mem.Allocator, h: finance.holdings.Holding) []const u8 {
    return arena.print("{s} × {s}", .{
        finance.format.qty(arena, h.quantity),
        finance.format.money(arena, h.market_price, h.currency),
    }) catch "";
}

pub fn gainPct(h: finance.holdings.Holding) ?f64 {
    const gain = h.unrealized_pnl_base orelse return null;
    const cost = h.cost_basis_base orelse return null;
    return if (@abs(cost) < 0.005) null else gain * 100.0 / @abs(cost);
}

pub fn toneClass(gain: ?f64) []const u8 {
    const v = gain orelse return "";
    return if (v >= 0.005) css.gain else if (v <= -0.005) css.loss else "";
}

pub fn isActivationKey(e: zx.client.Event) bool {
    const key = e.key() orelse return false;
    return std.mem.eql(u8, key, "Enter") or std.mem.eql(u8, key, " ");
}

pub fn formInt(fd: anytype, name: []const u8) !i64 {
    return std.fmt.parseInt(i64, fd.get(name) orelse "0", 10) catch error.InvalidName;
}
