// Country outlines (Natural Earth 1:50m), decoded only for the countries a film reaches.
const std = @import("std");
const travel = @import("../../../../travel.zig");
const geo = travel.geo;
const Vec3 = geo.Vec3;
const Borders = @This();

gpa: std.mem.Allocator,
data: []const u8,
countries: std.StringHashMapUnmanaged([]const []const Vec3) = .empty,

pub fn rings(b: *Borders, code: []const u8) []const []const Vec3 {
    if (b.data.len == 0 or code.len != 2) return &.{};
    if (b.countries.get(code)) |r| return r;
    const found = b.decode(code) catch return &.{};
    const key = b.gpa.dupe(u8, code) catch return found;
    b.countries.put(b.gpa, key, found) catch {};
    return found;
}

fn decode(b: *Borders, code: []const u8) ![]const []const Vec3 {
    var at: usize = 0;
    while (at + 8 <= b.data.len) {
        const name = b.data[at..][0..2];
        const count = std.mem.readInt(u16, b.data[at + 2 ..][0..2], .little);
        const size = std.mem.readInt(u32, b.data[at + 4 ..][0..4], .little);
        at += 8;
        if (!std.mem.eql(u8, name, code)) {
            at += size;
            continue;
        }
        const out = try b.gpa.alloc([]const Vec3, count);
        for (out) |*ring| {
            const n = std.mem.readInt(u32, b.data[at..][0..4], .little);
            var lng = std.mem.readInt(i32, b.data[at + 4 ..][0..4], .little);
            var lat = std.mem.readInt(i32, b.data[at + 8 ..][0..4], .little);
            at += 12;
            const points = try b.gpa.alloc(Vec3, n);
            points[0] = point(lng, lat);
            for (points[1..]) |*p| {
                lng += std.mem.readInt(i16, b.data[at..][0..2], .little);
                lat += std.mem.readInt(i16, b.data[at + 2 ..][0..2], .little);
                at += 4;
                p.* = point(lng, lat);
            }
            ring.* = points;
        }
        return out;
    }
    return &.{};
}

fn point(lng: i32, lat: i32) Vec3 {
    return geo.vec(.{ .lat = @as(f64, @floatFromInt(lat)) / 1e4, .lng = @as(f64, @floatFromInt(lng)) / 1e4 });
}

test "decodes the shipped outlines" {
    var arena: std.heap.ArenaAllocator = .init(std.testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    var b: Borders = .{ .gpa = a, .data = try std.Io.Dir.cwd().readFileAlloc(std.testing.io, "app/public/travel/countries.bin", a, .unlimited) };
    const bd = b.rings("BD");
    try std.testing.expect(bd.len > 0);
    for (bd[0]) |p| {
        const at = geo.point(p);
        try std.testing.expect(at.lat > 20 and at.lat < 27 and at.lng > 87 and at.lng < 93);
    }
    try std.testing.expectEqual(@as(usize, 0), b.rings("ZZ").len);
}
