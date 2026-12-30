// Reads Google Timeline exports and looks up cities, off the page and never on the server.
const std = @import("std");
const zx = @import("zx");
const cities = @import("../../../travel/cities.zig");
const timeline = @import("../../../travel/timeline.zig");

pub const City = cities.City;

pub const Import = struct {
    /// A JSON array of stops, as the stops route takes it.
    json: []const u8,
    stops: usize,
    problem: enum { none, not_timeline, no_visits } = .none,
};

var loaded: ?[]const City = null;

fn all() ![]const City {
    if (loaded == null) loaded = try cities.load(zx.allocator);
    return loaded.?;
}

pub fn import(gpa: std.mem.Allocator, export_json: []const u8) !Import {
    const stops = timeline.import(gpa, export_json, try all()) catch |err| return switch (err) {
        error.NotTimeline => .{ .json = "", .stops = 0, .problem = .not_timeline },
        error.NoVisits => .{ .json = "", .stops = 0, .problem = .no_visits },
        else => err,
    };
    return .{ .json = try std.json.Stringify.valueAlloc(gpa, stops, .{}), .stops = stops.len };
}

pub fn search(gpa: std.mem.Allocator, query: []const u8) ![]const City {
    return cities.search(gpa, try all(), query, 7);
}

pub fn near(_: std.mem.Allocator, lat: f64, lng: f64) !?City {
    return cities.nearest(try all(), .{ .lat = lat, .lng = lng });
}
