// GeoNames cities over 15,000 people (CC BY 4.0), largest first. Only the travel worker embeds it.
const std = @import("std");
const geo = @import("geo.zig");

pub const City = struct { name: []const u8, country: []const u8, lat: f64, lng: f64, people_k: u32 };

pub fn load(gpa: std.mem.Allocator) ![]const City {
    var out: std.ArrayList(City) = try .initCapacity(gpa, 32_000);
    var it = std.mem.tokenizeScalar(u8, @embedFile("cities.tsv"), '\n');
    while (it.next()) |line| {
        var f = std.mem.splitScalar(u8, line, '\t');
        try out.append(gpa, .{
            .name = f.next().?,
            .country = f.next().?,
            .lat = try std.fmt.parseFloat(f64, f.next().?),
            .lng = try std.fmt.parseFloat(f64, f.next().?),
            .people_k = try std.fmt.parseInt(u32, f.next().?, 10),
        });
    }
    return out.items;
}

/// The city a place would be named after: bigger cities reach further.
pub fn nearest(cities: []const City, p: geo.Point) ?City {
    return within(cities, p, 25) orelse within(cities, p, 400);
}

fn within(cities: []const City, p: geo.Point, reach: f64) ?City {
    var best: ?City = null;
    var best_score: f64 = std.math.inf(f64);
    for (cities) |c| {
        if (@abs(c.lat - p.lat) > 4) continue;
        const km = p.km(.{ .lat = c.lat, .lng = c.lng });
        if (km > reach) continue;
        const score = (km + 3) / std.math.pow(f64, @floatFromInt(c.people_k), 0.4);
        if (score < best_score) {
            best_score = score;
            best = c;
        }
    }
    return best;
}

pub fn search(arena: std.mem.Allocator, cities: []const City, query: []const u8, limit: usize) ![]const City {
    const q = std.mem.trim(u8, query, " ");
    if (q.len < 2) return &.{};
    var out: std.ArrayList(City) = .empty;
    for ([_]bool{ true, false }) |prefix| for (cities) |c| {
        if (out.items.len == limit) return out.items;
        const at = std.ascii.findIgnoreCase(c.name, q) orelse continue;
        if ((at == 0) == prefix) try out.append(arena, c);
    };
    return out.items;
}

test "names and searches" {
    var arena: std.heap.ArenaAllocator = .init(std.testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    const all = try load(a);
    try std.testing.expectEqualStrings("Dhaka", nearest(all, .{ .lat = 23.69, .lng = 90.46 }).?.name);
    try std.testing.expectEqualStrings("Cox's Bazar", nearest(all, .{ .lat = 21.42, .lng = 91.99 }).?.name);
    const found = try search(a, all, "kuala l", 5);
    try std.testing.expectEqualStrings("Kuala Lumpur", found[0].name);
}
