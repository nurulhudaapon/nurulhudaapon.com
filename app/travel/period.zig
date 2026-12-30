// Which part of the timeline a film covers.
const std = @import("std");
const day = @import("day.zig");
const places = @import("places.zig");
const Stop = @import("Stop.zig");

pub const Period = union(enum) {
    all,
    year: i64,
    /// Index into `trips`.
    trip: usize,
    /// Wall-clock seconds, both days included.
    between: [2]i64,

    /// `all`, `y2025`, `t3` or `2025-01-01..2025-02-01`.
    pub fn parse(text: []const u8) Period {
        if (text.len > 1 and text[0] == 'y') if (std.fmt.parseInt(i64, text[1..], 10)) |y| return .{ .year = y } else |_| {};
        if (text.len > 1 and text[0] == 't') if (std.fmt.parseInt(usize, text[1..], 10)) |i| return .{ .trip = i } else |_| {};
        if (std.mem.indexOf(u8, text, "..")) |at| {
            const from = day.parse(text[0..at]) orelse 0;
            const to = day.parse(text[at + 2 ..]) orelse std.math.maxInt(i32);
            return .{ .between = .{ from, to + std.time.s_per_day - 1 } };
        }
        return .all;
    }
};

/// Shown stops away from home, from the home stop before them to the one after.
pub const Trip = struct { first: usize, last: usize, stops: []const Stop };

pub fn trips(arena: std.mem.Allocator, stops: []const Stop) ![]const Trip {
    var out: std.ArrayList(Trip) = .empty;
    var start: usize = 0;
    var away = false;
    for (stops, 0..) |s, i| {
        if (s.hidden) continue;
        if (!s.home) {
            away = true;
            continue;
        }
        if (away) try out.append(arena, .{ .first = start, .last = i, .stops = stops[start .. i + 1] });
        start = i;
        away = false;
    }
    if (away) try out.append(arena, .{ .first = start, .last = stops.len - 1, .stops = stops[start..] });
    return out.items;
}

pub fn select(arena: std.mem.Allocator, stops: []const Stop, period: Period) ![]const Stop {
    const span: [2]i64 = switch (period) {
        .all => return stops,
        .year => |y| .{ day.fromCivil(y, 1, 1), day.fromCivil(y + 1, 1, 1) - 1 },
        .between => |b| b,
        .trip => |i| {
            const all = try trips(arena, stops);
            if (i >= all.len) return &.{};
            const out = try arena.dupe(Stop, all[i].stops);
            // The stays at home on either side aren't part of the trip.
            if (out[0].home) out[0].arrived = out[0].left;
            const end = &out[out.len - 1];
            if (end.home) end.left = end.arrived;
            return out;
        },
    };
    var out: std.ArrayList(Stop) = .empty;
    for (stops) |s| {
        if (s.left < span[0] or s.arrived > span[1]) continue;
        var clipped = s;
        clipped.arrived = @max(s.arrived, span[0]);
        clipped.left = @min(s.left, span[1]);
        try out.append(arena, clipped);
    }
    return out.items;
}

/// Countries visited, or places for a trip within the home country.
pub fn tripName(arena: std.mem.Allocator, trip: Trip) ![]const u8 {
    const home = for (trip.stops) |s| {
        if (s.home) break s.country;
    } else "";
    var names: std.ArrayList([]const u8) = .empty;
    for ([_]bool{ true, false }) |abroad| {
        for (trip.stops) |s| {
            if (s.hidden or s.home or (abroad and std.mem.eql(u8, s.country, home))) continue;
            const name = if (abroad) places.countryName(s.country) else s.place;
            for (names.items) |n| {
                if (std.mem.eql(u8, n, name)) break;
            } else try names.append(arena, name);
        }
        if (names.items.len > 0) break;
    }
    const n = names.items;
    return switch (n.len) {
        0 => "Trip",
        1 => n[0],
        2 => arena.print("{s} & {s}", .{ n[0], n[1] }),
        3 => arena.print("{s}, {s} & {s}", .{ n[0], n[1], n[2] }),
        else => arena.print("{s}, {s} & {d} more", .{ n[0], n[1], n.len - 2 }),
    };
}

pub fn title(arena: std.mem.Allocator, stops: []const Stop, period: Period) ![]const u8 {
    return switch (period) {
        .all, .between => "My travels",
        .year => |y| arena.print("{d} in travel", .{@as(u64, @intCast(@max(0, y)))}),
        .trip => |i| {
            const all = try trips(arena, stops);
            return if (i < all.len) tripName(arena, all[i]) else "My travels";
        },
    };
}

test "years clip stays, trips run home to home" {
    var arena: std.heap.ArenaAllocator = .init(std.testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    const d = struct {
        fn at(text: []const u8) i64 {
            return day.parse(text).?;
        }
    }.at;
    const stops = [_]Stop{
        .{ .place = "Dhaka", .country = "BD", .lat = 23, .lng = 90, .arrived = d("2024-01-01"), .left = d("2025-07-11"), .home = true },
        .{ .place = "Bangkok", .country = "TH", .lat = 13, .lng = 100, .arrived = d("2025-07-12"), .left = d("2025-07-12"), .hidden = true },
        .{ .place = "Ipoh", .country = "MY", .lat = 4, .lng = 101, .arrived = d("2025-07-13"), .left = d("2025-07-15") },
        .{ .place = "Dhaka", .country = "BD", .lat = 23, .lng = 90, .arrived = d("2025-07-20"), .left = d("2026-01-17"), .home = true },
        .{ .place = "Sylhet", .country = "BD", .lat = 24, .lng = 91, .arrived = d("2026-01-18"), .left = d("2026-01-20") },
    };
    const y = try select(a, &stops, .parse("y2025"));
    try std.testing.expectEqual(@as(usize, 4), y.len);
    try std.testing.expectEqualStrings("2025-01-01", day.iso(a, y[0].arrived));
    try std.testing.expectEqualStrings("2025-12-31", day.iso(a, y[3].left));

    const all = try trips(a, &stops);
    try std.testing.expectEqual(@as(usize, 2), all.len);
    try std.testing.expectEqualStrings("Malaysia", try tripName(a, all[0]));
    try std.testing.expectEqualStrings("Sylhet", try tripName(a, all[1]));
    const trip = try select(a, &stops, .{ .trip = 0 });
    try std.testing.expectEqualStrings("2025-07-11", day.iso(a, trip[0].arrived));
    try std.testing.expectEqual(@as(usize, 1), (try select(a, &stops, .parse("2026-01-18..2026-01-19"))).len);
}
