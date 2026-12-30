// Civil dates from wall-clock seconds, which carry no timezone.
const std = @import("std");

pub const Date = struct { year: i64, month: u8, day: u8 };

const months = [_][]const u8{ "Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec" };

pub fn of(seconds: i64) Date {
    const z = @divFloor(seconds, std.time.s_per_day) + 719468;
    const era = @divFloor(z, 146097);
    const doe = z - era * 146097;
    const yoe = @divFloor(doe - @divFloor(doe, 1460) + @divFloor(doe, 36524) - @divFloor(doe, 146096), 365);
    const doy = doe - (365 * yoe + @divFloor(yoe, 4) - @divFloor(yoe, 100));
    const mp = @divFloor(5 * doy + 2, 153);
    const m = if (mp < 10) mp + 3 else mp - 9;
    return .{
        .year = yoe + era * 400 + @intFromBool(m <= 2),
        .month = @intCast(m),
        .day = @intCast(doy - @divFloor(153 * mp + 2, 5) + 1),
    };
}

pub fn fromCivil(year: i64, month: i64, d: i64) i64 {
    const y = if (month <= 2) year - 1 else year;
    const era = @divFloor(y, 400);
    const yoe = y - era * 400;
    const doy = @divFloor(153 * @mod(month + 9, 12) + 2, 5) + d - 1;
    const doe = yoe * 365 + @divFloor(yoe, 4) - @divFloor(yoe, 100) + doy;
    return (era * 146097 + doe - 719468) * std.time.s_per_day;
}

/// `YYYY-MM-DD`
pub fn parse(text: []const u8) ?i64 {
    if (text.len != 10 or text[4] != '-' or text[7] != '-') return null;
    const y = std.fmt.parseInt(u16, text[0..4], 10) catch return null;
    const m = std.fmt.parseInt(u8, text[5..7], 10) catch return null;
    const d = std.fmt.parseInt(u8, text[8..10], 10) catch return null;
    if (y < 1900 or m < 1 or m > 12 or d < 1 or d > 31) return null;
    const s = fromCivil(y, m, d);
    return if (of(s).day == d) s else null;
}

pub fn iso(arena: std.mem.Allocator, s: i64) []const u8 {
    const d = of(s);
    return arena.print("{d:0>4}-{d:0>2}-{d:0>2}", .{ @as(u64, @intCast(@max(0, d.year))), d.month, d.day }) catch "";
}

pub fn monthYear(arena: std.mem.Allocator, s: i64) []const u8 {
    const d = of(s);
    return arena.print("{s} {d}", .{ months[d.month - 1], d.year }) catch "";
}

pub fn range(arena: std.mem.Allocator, from: i64, to: i64) []const u8 {
    const a = of(from);
    const b = of(to);
    if (a.year != b.year)
        return arena.print("{d} {s} {d} – {d} {s} {d}", .{ a.day, months[a.month - 1], a.year, b.day, months[b.month - 1], b.year }) catch "";
    if (a.month != b.month)
        return arena.print("{d} {s} – {d} {s} {d}", .{ a.day, months[a.month - 1], b.day, months[b.month - 1], b.year }) catch "";
    if (a.day != b.day)
        return arena.print("{d} – {d} {s} {d}", .{ a.day, b.day, months[b.month - 1], b.year }) catch "";
    return arena.print("{d} {s} {d}", .{ a.day, months[a.month - 1], a.year }) catch "";
}

test "dates" {
    var arena: std.heap.ArenaAllocator = .init(std.testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    const s = parse("2025-07-12").?;
    try std.testing.expectEqualStrings("2025-07-12", iso(a, s));
    try std.testing.expectEqualStrings("12 – 14 Jul 2025", range(a, s, s + 2 * std.time.s_per_day));
    try std.testing.expectEqualStrings("12 Jul – 1 Aug 2025", range(a, s, parse("2025-08-01").?));
    try std.testing.expectEqual(@as(?i64, null), parse("2025-02-30"));
    try std.testing.expectEqualStrings("2024-02-29", iso(a, parse("2024-02-29").?));
}
