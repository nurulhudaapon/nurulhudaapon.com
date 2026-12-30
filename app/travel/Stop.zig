const std = @import("std");
const geo = @import("geo.zig");
const Stop = @This();

id: i64 = 0,
source: Source = .manual,
place: []const u8,
country: []const u8 = "",
lat: f64,
lng: f64,
/// Wall-clock seconds at the place.
arrived: i64,
left: i64,
/// How the stop was reached.
mode: Mode = .auto,
/// Ground track from the previous stop: `lat,lng;lat,lng`.
route: []const u8 = "",
home: bool = false,
hidden: bool = false,
/// Set by hand, so imports leave it alone.
edited: bool = false,
photos: []const Photo = &.{},

pub const Photo = struct { id: i64, width: u32, height: u32 };

pub const Source = enum { google, manual };

pub const Mode = enum {
    auto,
    flight,
    car,
    motorcycle,
    bus,
    train,
    ferry,
    walk,

    pub fn label(m: Mode) []const u8 {
        return switch (m) {
            .auto => "Auto",
            .flight => "Flight",
            .car => "Car",
            .motorcycle => "Motorcycle",
            .bus => "Bus",
            .train => "Train",
            .ferry => "Ferry",
            .walk => "Walk",
        };
    }
};

pub fn point(s: Stop) geo.Point {
    return .{ .lat = s.lat, .lng = s.lng };
}

pub fn formatRoute(arena: std.mem.Allocator, points: []const geo.Point) ![]const u8 {
    var w: std.Io.Writer.Allocating = .init(arena);
    for (points, 0..) |p, i| {
        if (i > 0) w.writer.writeByte(';') catch return error.OutOfMemory;
        w.writer.print("{d:.3},{d:.3}", .{ p.lat, p.lng }) catch return error.OutOfMemory;
    }
    return w.written();
}

pub fn parseRoute(arena: std.mem.Allocator, text: []const u8) ![]const geo.Point {
    var out: std.ArrayList(geo.Point) = .empty;
    var it = std.mem.tokenizeScalar(u8, text, ';');
    while (it.next()) |pair| {
        const comma = std.mem.indexOfScalar(u8, pair, ',') orelse continue;
        const p: geo.Point = .{
            .lat = std.fmt.parseFloat(f64, pair[0..comma]) catch continue,
            .lng = std.fmt.parseFloat(f64, pair[comma + 1 ..]) catch continue,
        };
        if (p.valid()) try out.append(arena, p);
    }
    return out.items;
}

test "routes round-trip" {
    var arena: std.heap.ArenaAllocator = .init(std.testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    const text = try formatRoute(a, &.{ .{ .lat = 23.71, .lng = 90.407 }, .{ .lat = -1.5, .lng = -170 } });
    try std.testing.expectEqualStrings("23.710,90.407;-1.500,-170.000", text);
    const back = try parseRoute(a, text);
    try std.testing.expectEqual(@as(usize, 2), back.len);
    try std.testing.expectEqual(@as(f64, -1.5), back[1].lat);
    try std.testing.expectEqual(@as(usize, 0), (try parseRoute(a, "x;1;99,999")).len);
}
