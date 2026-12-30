const std = @import("std");
const allocations = @import("allocations.zig");

pub const Buy = struct {
    name: []const u8,
    target_pct: f64,
    amount: f64,
    before_pct: f64,
    after_pct: f64,
};

/// Splits `amount` of new money (USD) across the classes with a target, buys only.
/// The classes furthest below their target fill first, until all are level.
pub fn split(arena: std.mem.Allocator, actuals: []const allocations.Actual, targets: []const allocations.Target, amount: f64) ![]const Buy {
    var held: f64 = 0;
    for (actuals) |a| held += a.actual_value;

    var parts: std.ArrayList(Part) = .empty;
    for (targets) |t| if (t.target_pct > 0) {
        try parts.append(arena, .{ .name = t.name, .weight = t.target_pct, .value = valueOf(actuals, t.name) });
    };
    if (parts.items.len == 0) return &.{};
    std.mem.sort(Part, parts.items, {}, Part.isFurtherBelow);

    // `level` is the value per point of target that the filled classes reach together.
    var value: f64 = 0;
    var weight: f64 = 0;
    var level: f64 = 0;
    for (parts.items) |p| {
        if (weight > 0 and level <= p.fill()) break;
        value += p.value;
        weight += p.weight;
        level = (amount + value) / weight;
    }

    const buys = try arena.alloc(Buy, parts.items.len);
    var left = cents(amount);
    for (parts.items, buys) |p, *buy| {
        const share = @min(left, @floor(@max(0, level * p.weight - p.value) * 100 + 0.001));
        left -= share;
        buy.* = .{ .name = p.name, .target_pct = p.weight, .amount = share / 100, .before_pct = 0, .after_pct = 0 };
    }
    // The class furthest below always gets some, so it takes the rounding.
    buys[0].amount += left / 100;

    for (parts.items, buys) |p, *buy| {
        buy.before_pct = pct(p.value, held);
        buy.after_pct = pct(p.value + buy.amount, held + amount);
    }
    std.mem.sort(Buy, buys, {}, largerFirst);
    return buys;
}

const Part = struct {
    name: []const u8,
    weight: f64,
    value: f64,

    fn fill(p: Part) f64 {
        return p.value / p.weight;
    }

    fn isFurtherBelow(_: void, a: Part, b: Part) bool {
        return a.fill() < b.fill();
    }
};

fn largerFirst(_: void, a: Buy, b: Buy) bool {
    return a.amount > b.amount;
}

fn valueOf(actuals: []const allocations.Actual, name: []const u8) f64 {
    for (actuals) |a| if (std.mem.eql(u8, a.name, name)) return a.actual_value;
    return 0;
}

fn cents(amount: f64) f64 {
    return @round(amount * 100);
}

fn pct(part: f64, whole: f64) f64 {
    return if (whole > 0) part * 100 / whole else 0;
}

/// A positive amount as typed, such as `$1,500.50`.
pub fn parseAmount(raw: []const u8) ?f64 {
    var buf: [32]u8 = undefined;
    var len: usize = 0;
    for (std.mem.trim(u8, raw, " \t\r\n$")) |c| {
        if (c == ',') continue;
        if (!std.ascii.isDigit(c) and c != '.') return null;
        if (len == buf.len) return null;
        buf[len] = c;
        len += 1;
    }
    const amount = std.fmt.parseFloat(f64, buf[0..len]) catch return null;
    return if (amount >= 0.01 and amount <= 1e12) amount else null;
}

const Held = struct { []const u8, f64 };
const Want = struct { []const u8, f64 };

fn expectSplit(held: []const Held, want_pct: []const Want, amount: f64, expected: []const Want) !void {
    var arena_state: std.heap.ArenaAllocator = .init(std.testing.allocator);
    defer arena_state.deinit();
    const arena = arena_state.allocator();
    const actuals = try arena.alloc(allocations.Actual, held.len);
    for (held, actuals) |h, *a| a.* = .{ .name = h[0], .actual_value = h[1], .target_pct = 0, .actual_pct = 0, .sort_order = 0 };
    const targets = try arena.alloc(allocations.Target, want_pct.len);
    for (want_pct, targets) |w, *t| t.* = .{ .id = 0, .name = w[0], .target_pct = w[1], .sort_order = 0, .notes = null };

    const buys = try split(arena, actuals, targets, amount);
    try std.testing.expectEqual(expected.len, buys.len);
    var total: f64 = 0;
    for (expected, buys) |e, b| {
        try std.testing.expectEqualStrings(e[0], b.name);
        try std.testing.expectApproxEqAbs(e[1], b.amount, 0.001);
        total += b.amount;
    }
    if (buys.len > 0) try std.testing.expectApproxEqAbs(amount, total, 0.001);
}

test split {
    // Enough to reach every target.
    try expectSplit(&.{ .{ "Stocks", 600 }, .{ "Bonds", 200 } }, &.{ .{ "Stocks", 60 }, .{ "Bonds", 40 } }, 200, &.{ .{ "Bonds", 200 }, .{ "Stocks", 0 } });
    // Not enough: all of it goes to the class furthest below.
    try expectSplit(&.{ .{ "Stocks", 900 }, .{ "Bonds", 100 } }, &.{ .{ "Stocks", 50 }, .{ "Bonds", 50 } }, 100, &.{ .{ "Bonds", 100 }, .{ "Stocks", 0 } });
    // A target with nothing held yet, and a held class without a target.
    try expectSplit(&.{ .{ "Stocks", 500 }, .{ "Art", 900 } }, &.{ .{ "Stocks", 50 }, .{ "Gold", 50 } }, 700, &.{ .{ "Gold", 600 }, .{ "Stocks", 100 } });
    // From nothing, with targets that don't add up to 100 and cents left over.
    try expectSplit(&.{}, &.{ .{ "A", 10 }, .{ "B", 10 }, .{ "C", 10 } }, 100, &.{ .{ "A", 33.34 }, .{ "B", 33.33 }, .{ "C", 33.33 } });
    try expectSplit(&.{.{ "Stocks", 500 }}, &.{.{ "Stocks", 0 }}, 100, &.{});
}

test parseAmount {
    try std.testing.expectEqual(1500.5, parseAmount(" $1,500.50 ").?);
    for ([_][]const u8{ "", "0", "-5", "abc", "1e9", "1.2.3", "inf" }) |bad| try std.testing.expectEqual(null, parseAmount(bad));
}
