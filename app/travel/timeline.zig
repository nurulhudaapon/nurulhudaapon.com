// Google Maps Timeline exports (iOS, Android and Takeout) condensed into city-level stops.
const std = @import("std");
const geo = @import("geo.zig");
const day = @import("day.zig");
const cities = @import("cities.zig");
const Stop = @import("Stop.zig");

const Point = geo.Point;
const hour = std.time.s_per_hour;

const same_place_km = 30;
const home_km = 35;
/// Shorter visits, such as layovers, start out hidden.
const min_stay = hour;

const Name = struct { place: []const u8, country: []const u8 };
const Visit = struct { start: i64, end: i64, offset: i64, at: Point, name: ?Name = null };
const Move = struct { start: i64, end: i64, from: Point, to: Point, km: f64, mode: Stop.Mode };
const Fix = struct { time: i64, at: Point };

const Log = struct {
    visits: std.ArrayList(Visit) = .empty,
    moves: std.ArrayList(Move) = .empty,
    fixes: std.ArrayList(Fix) = .empty,
};

const Value = std.json.Value;

const Segment = struct {
    startTime: []const u8 = "",
    endTime: []const u8 = "",
    startTimeTimezoneUtcOffsetMinutes: ?i64 = null,
    visit: ?struct {
        hierarchyLevel: Value = .null,
        /// `name` and `country` aren't Google's: a hand-edited file sets them to keep a place as it is.
        topCandidate: struct { placeLocation: Value = .null, name: []const u8 = "", country: []const u8 = "" } = .{},
    } = null,
    activity: ?struct {
        start: Value = .null,
        end: Value = .null,
        distanceMeters: ?f64 = null,
        topCandidate: struct { type: []const u8 = "" } = .{},
    } = null,
    timelinePath: ?[]const struct {
        point: []const u8 = "",
        time: []const u8 = "",
        durationMinutesOffsetFromStartTime: ?f64 = null,
    } = null,
};

const E7 = struct {
    latitudeE7: ?i64 = null,
    longitudeE7: ?i64 = null,
    latE7: ?i64 = null,
    lngE7: ?i64 = null,

    fn point(e: E7) ?Point {
        const p: Point = .{
            .lat = @as(f64, @floatFromInt(e.latitudeE7 orelse e.latE7 orelse return null)) / 1e7,
            .lng = @as(f64, @floatFromInt(e.longitudeE7 orelse e.lngE7 orelse return null)) / 1e7,
        };
        return if (p.valid()) p else null;
    }
};

const Span = struct { startTimestamp: []const u8 = "", endTimestamp: []const u8 = "" };

const TakeoutObject = struct {
    placeVisit: ?struct { location: E7 = .{}, duration: Span = .{} } = null,
    activitySegment: ?struct {
        startLocation: E7 = .{},
        endLocation: E7 = .{},
        duration: Span = .{},
        distance: ?f64 = null,
        activityType: []const u8 = "",
        waypointPath: struct { waypoints: []const E7 = &.{} } = .{},
    } = null,
};

const Object = struct {
    semanticSegments: []const Segment = &.{},
    timelineObjects: []const TakeoutObject = &.{},
};

pub const Error = error{ NotTimeline, NoVisits } || std.mem.Allocator.Error;

pub fn import(arena: std.mem.Allocator, json: []const u8, all_cities: []const cities.City) Error![]const Stop {
    const log = try read(arena, json);
    if (log.visits.items.len == 0) return error.NoVisits;
    return condense(arena, log, all_cities);
}

fn read(arena: std.mem.Allocator, json: []const u8) Error!Log {
    const options: std.json.ParseOptions = .{ .ignore_unknown_fields = true };
    const text = std.mem.trim(u8, if (std.mem.startsWith(u8, json, "\xEF\xBB\xBF")) json[3..] else json, " \t\r\n");
    if (text.len == 0) return error.NotTimeline;

    var log: Log = .{};
    if (text[0] == '[') {
        const segments = std.json.parseFromSliceLeaky([]const Segment, arena, text, options) catch |err| return parseError(err);
        for (segments) |s| try addSegment(arena, &log, s);
    } else {
        const object = std.json.parseFromSliceLeaky(Object, arena, text, options) catch |err| return parseError(err);
        for (object.semanticSegments) |s| try addSegment(arena, &log, s);
        for (object.timelineObjects) |o| try addTakeout(arena, &log, o);
    }
    std.mem.sort(Visit, log.visits.items, {}, struct {
        fn lt(_: void, a: Visit, b: Visit) bool {
            return a.start < b.start;
        }
    }.lt);
    std.mem.sort(Fix, log.fixes.items, {}, struct {
        fn lt(_: void, a: Fix, b: Fix) bool {
            return a.time < b.time;
        }
    }.lt);
    return log;
}

fn parseError(err: anyerror) Error {
    return if (err == error.OutOfMemory) error.OutOfMemory else error.NotTimeline;
}

fn addSegment(arena: std.mem.Allocator, log: *Log, s: Segment) !void {
    const start = parseTime(s.startTime) orelse return;
    const end = parseTime(s.endTime) orelse return;
    if (s.visit) |v| {
        const nested = switch (v.hierarchyLevel) {
            .integer => |n| n > 0,
            .string => |n| !std.mem.eql(u8, n, "0"),
            else => false,
        };
        if (!nested) if (location(v.topCandidate.placeLocation)) |at| try log.visits.append(arena, .{
            .start = start.utc,
            .end = end.utc,
            .offset = if (s.startTimeTimezoneUtcOffsetMinutes) |m| m * 60 else start.offset orelse solarOffset(at),
            .at = at,
            .name = if (v.topCandidate.name.len > 0) .{ .place = v.topCandidate.name, .country = v.topCandidate.country } else null,
        });
    }
    if (s.activity) |a| {
        const from = location(a.start) orelse return;
        const to = location(a.end) orelse return;
        try addMove(arena, log, start.utc, end.utc, from, to, (a.distanceMeters orelse 0) / 1000, a.topCandidate.type);
    }
    for (s.timelinePath orelse &.{}) |p| {
        const at = parsePoint(p.point) orelse continue;
        const time = if (parseTime(p.time)) |t| t.utc else start.utc + @as(i64, @intFromFloat((p.durationMinutesOffsetFromStartTime orelse 0) * 60));
        try log.fixes.append(arena, .{ .time = time, .at = at });
    }
}

fn addTakeout(arena: std.mem.Allocator, log: *Log, o: TakeoutObject) !void {
    if (o.placeVisit) |v| {
        const at = v.location.point() orelse return;
        const start = parseTime(v.duration.startTimestamp) orelse return;
        const end = parseTime(v.duration.endTimestamp) orelse return;
        try log.visits.append(arena, .{ .start = start.utc, .end = end.utc, .offset = solarOffset(at), .at = at });
    }
    if (o.activitySegment) |a| {
        const start = parseTime(a.duration.startTimestamp) orelse return;
        const end = parseTime(a.duration.endTimestamp) orelse return;
        const from = a.startLocation.point() orelse return;
        const to = a.endLocation.point() orelse return;
        try addMove(arena, log, start.utc, end.utc, from, to, (a.distance orelse 0) / 1000, a.activityType);
        const n: i64 = @intCast(a.waypointPath.waypoints.len);
        for (a.waypointPath.waypoints, 1..) |w, i| if (w.point()) |at| try log.fixes.append(arena, .{
            .time = start.utc + @divTrunc((end.utc - start.utc) * @as(i64, @intCast(i)), n + 1),
            .at = at,
        });
    }
}

fn addMove(arena: std.mem.Allocator, log: *Log, start: i64, end: i64, from: Point, to: Point, km: f64, kind: []const u8) !void {
    const distance = @max(km, from.km(to));
    var mode = modeOf(kind);
    const hours = @as(f64, @floatFromInt(@max(60, end - start))) / hour;
    if (mode != .train and distance > 120 and distance / hours > 160) mode = .flight;
    try log.moves.append(arena, .{ .start = start, .end = end, .from = from, .to = to, .km = distance, .mode = mode });
    try log.fixes.append(arena, .{ .time = start, .at = from });
    try log.fixes.append(arena, .{ .time = end, .at = to });
}

fn modeOf(kind: []const u8) Stop.Mode {
    const words = .{
        .{ "fly", Stop.Mode.flight },    .{ "motorcycl", .motorcycle }, .{ "bus", .bus },
        .{ "train", .train },            .{ "subway", .train },         .{ "tram", .train },
        .{ "ferry", .ferry },            .{ "boat", .ferry },           .{ "sailing", .ferry },
        .{ "walk", .walk },              .{ "run", .walk },             .{ "hik", .walk },
        .{ "vehicle", .car },            .{ "taxi", .car },             .{ "driv", .car },
    };
    inline for (words) |w| if (std.ascii.findIgnoreCase(kind, w[0]) != null) return w[1];
    return .auto;
}

const Time = struct { utc: i64, offset: ?i64 };

fn parseTime(text: []const u8) ?Time {
    if (text.len < 20) return null;
    const date = day.parse(text[0..10]) orelse return null;
    const h = std.fmt.parseInt(i64, text[11..13], 10) catch return null;
    const m = std.fmt.parseInt(i64, text[14..16], 10) catch return null;
    const s = std.fmt.parseInt(i64, text[17..19], 10) catch return null;
    const local = date + h * hour + m * 60 + s;
    if (text[text.len - 1] == 'Z') return .{ .utc = local, .offset = null };
    if (text.len < 25) return null;
    const zone = text[text.len - 6 ..];
    if ((zone[0] != '+' and zone[0] != '-') or zone[3] != ':') return null;
    const zh = std.fmt.parseInt(i64, zone[1..3], 10) catch return null;
    const zm = std.fmt.parseInt(i64, zone[4..6], 10) catch return null;
    const offset = (zh * hour + zm * 60) * @as(i64, if (zone[0] == '-') -1 else 1);
    return .{ .utc = local - offset, .offset = offset };
}

fn solarOffset(p: Point) i64 {
    return @as(i64, @intFromFloat(@round(p.lng / 15))) * hour;
}

fn location(v: Value) ?Point {
    return switch (v) {
        .string => |s| parsePoint(s),
        .object => |o| if (o.get("latLng")) |inner| location(inner) else null,
        else => null,
    };
}

/// `geo:23.7,90.4` (iOS) or `23.7°, 90.4°` (Android).
fn parsePoint(text: []const u8) ?Point {
    const s = if (std.mem.startsWith(u8, text, "geo:")) text[4..] else text;
    const comma = std.mem.indexOfScalar(u8, s, ',') orelse return null;
    const p: Point = .{
        .lat = std.fmt.parseFloat(f64, std.mem.trim(u8, s[0..comma], " °")) catch return null,
        .lng = std.fmt.parseFloat(f64, std.mem.trim(u8, s[comma + 1 ..], " °")) catch return null,
    };
    return if (p.valid()) p else null;
}

const Stay = struct {
    first: i64,
    last: i64,
    offset: i64,
    /// Where the first visit was; later ones are compared with it.
    anchor: Point,
    main: Point,
    main_time: i64,
    home: ?usize,
    city: ?cities.City = null,
    name: ?Name = null,
};

fn condense(arena: std.mem.Allocator, log: Log, all_cities: []const cities.City) ![]const Stop {
    const homes = try findHomes(arena, log.visits.items);
    var stays: std.ArrayList(Stay) = .empty;
    for (log.visits.items) |v| {
        const home: ?usize = for (homes, 0..) |h, i| {
            if (h.km(v.at) < home_km) break i;
        } else null;
        if (v.name == null and stays.items.len > 0 and stays.items[stays.items.len - 1].name == null) {
            const cur = &stays.items[stays.items.len - 1];
            const same = if (home != null or cur.home != null) std.meta.eql(home, cur.home) else cur.anchor.km(v.at) < same_place_km;
            if (same) {
                cur.last = @max(cur.last, v.end);
                if (v.end - v.start > cur.main_time) {
                    cur.main = v.at;
                    cur.main_time = v.end - v.start;
                }
                continue;
            }
        }
        try stays.append(arena, .{
            .first = v.start,
            .last = v.end,
            .offset = v.offset,
            .anchor = v.at,
            .main = v.at,
            .main_time = v.end - v.start,
            .home = home,
            .name = v.name,
        });
    }

    var merged: std.ArrayList(Stay) = .empty;
    for (stays.items) |*s| {
        s.city = cities.nearest(all_cities, if (s.home) |h| homes[h] else s.main);
        if (s.name == null and merged.items.len > 0 and merged.items[merged.items.len - 1].name == null) {
            const prev = &merged.items[merged.items.len - 1];
            const same_city = s.city != null and prev.city != null and s.city.?.name.ptr == prev.city.?.name.ptr;
            if (same_city and std.meta.eql(s.home, prev.home)) {
                prev.last = @max(prev.last, s.last);
                if (s.main_time > prev.main_time) {
                    prev.main = s.main;
                    prev.main_time = s.main_time;
                }
                continue;
            }
        }
        try merged.append(arena, s.*);
    }

    const out = try arena.alloc(Stop, merged.items.len);
    for (merged.items, out, 0..) |s, *stop, i| {
        // Home is shown as its city, not as an address.
        const at: Point = if (s.home != null and s.city != null) .{ .lat = s.city.?.lat, .lng = s.city.?.lng } else if (s.name != null) s.main else round(s.main);
        stop.* = .{
            .source = .google,
            .place = if (s.name) |n| n.place else if (s.city) |c| c.name else "Unknown place",
            .country = if (s.name) |n| n.country else if (s.city) |c| c.country else "",
            .lat = at.lat,
            .lng = at.lng,
            .arrived = s.first + s.offset,
            .left = s.last + s.offset,
            .home = s.home != null,
            .edited = s.name != null,
            .hidden = s.name == null and s.home == null and s.last - s.first < min_stay,
        };
        if (i == 0) continue;
        const from = merged.items[i - 1];
        const leg = try journey(arena, log, from.last, s.first, out[i - 1].point(), at);
        stop.mode = leg.mode;
        stop.route = leg.route;
    }
    return out;
}

fn round(p: Point) Point {
    return .{ .lat = @round(p.lat * 100) / 100, .lng = @round(p.lng * 100) / 100 };
}

/// Places holding at least a quarter of the recorded time.
fn findHomes(arena: std.mem.Allocator, visits: []const Visit) ![]const Point {
    const Cluster = struct { at: Point, time: i64 };
    var clusters: std.ArrayList(Cluster) = .empty;
    var total: i64 = 0;
    for (visits) |v| {
        const time = @max(0, v.end - v.start);
        total += time;
        for (clusters.items) |*c| {
            if (c.at.km(v.at) >= home_km) continue;
            const w = @as(f64, @floatFromInt(time)) / @as(f64, @floatFromInt(@max(1, c.time + time)));
            c.at = .{ .lat = geo.lerp(c.at.lat, v.at.lat, w), .lng = geo.lerp(c.at.lng, v.at.lng, w) };
            c.time += time;
            break;
        } else try clusters.append(arena, .{ .at = v.at, .time = time });
    }
    var homes: std.ArrayList(Point) = .empty;
    for (clusters.items) |c| if (c.time * 4 >= total and c.time > 0) try homes.append(arena, c.at);
    return homes.items;
}

const Journey = struct { mode: Stop.Mode, route: []const u8 = "" };

fn journey(arena: std.mem.Allocator, log: Log, left: i64, arrived: i64, a: Point, b: Point) !Journey {
    const slack = 15 * 60;
    const direct = a.km(b);
    var by_mode: [std.enums.values(Stop.Mode).len]f64 = @splat(0);
    for (log.moves.items) |m| {
        if (m.start < left - slack or m.end > arrived + slack) continue;
        by_mode[@backingInt(m.mode)] += m.km;
    }
    const flown = by_mode[@backingInt(Stop.Mode.flight)];
    by_mode[@backingInt(Stop.Mode.auto)] = 0;
    const top = std.mem.indexOfMax(f64, &by_mode);

    const hours = @as(f64, @floatFromInt(@max(600, arrived - left))) / hour;
    const by_ground = by_mode[top] > direct * 0.5 and top != @backingInt(Stop.Mode.flight);
    const mode: Stop.Mode = if (flown > direct * 0.4 or (!by_ground and (direct > 350 or (direct > 250 and direct / hours > 110))))
        .flight
    else if (by_mode[top] > direct * 0.3 and top != @backingInt(Stop.Mode.walk))
        @fromBackingInt(@as(@typeInfo(Stop.Mode).@"enum".tag_type, @intCast(top)))
    else
        .car;
    if (mode == .flight) return .{ .mode = mode };

    var points: std.ArrayList(Point) = .empty;
    try points.append(arena, a);
    var walked: f64 = 0;
    for (log.fixes.items) |f| {
        if (f.time < left or f.time > arrived) continue;
        // Also keeps the track clear of addresses.
        if (f.at.km(a) < 6 or f.at.km(b) < 6) continue;
        const step = points.items[points.items.len - 1].km(f.at);
        if (step < 1) continue;
        walked += step;
        try points.append(arena, f.at);
    }
    walked += points.items[points.items.len - 1].km(b);
    try points.append(arena, b);
    if (points.items.len == 2 or walked > direct * 2.5) return .{ .mode = mode };

    const line = try geo.simplify(arena, points.items, @max(0.8, direct / 200));
    return .{ .mode = mode, .route = try Stop.formatRoute(arena, line[1 .. line.len - 1]) };
}

const testing = std.testing;

test "iOS export: home, trip, layover and return" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    const json =
        \\[{"startTime":"2025-01-01T00:00:00.000+06:00","endTime":"2025-07-11T20:00:00.000+06:00","visit":{"hierarchyLevel":"0","topCandidate":{"placeLocation":"geo:23.69,90.46"}}},
        \\{"startTime":"2025-07-11T21:44:00.000+06:00","endTime":"2025-07-12T00:10:00.000+06:00","activity":{"start":"geo:23.84,90.40","end":"geo:13.68,100.75","distanceMeters":"1568000.0","topCandidate":{"type":"flying"}}},
        \\{"startTime":"2025-07-12T01:30:00.000+07:00","endTime":"2025-07-12T01:50:00.000+07:00","visit":{"hierarchyLevel":"0","topCandidate":{"placeLocation":"geo:13.68,100.75"}}},
        \\{"startTime":"2025-07-12T14:00:00.000+08:00","endTime":"2025-07-14T10:00:00.000+08:00","visit":{"hierarchyLevel":"0","topCandidate":{"placeLocation":"geo:3.15,101.71"}}},
        \\{"startTime":"2025-07-13T14:00:00.000+08:00","endTime":"2025-07-13T15:00:00.000+08:00","visit":{"hierarchyLevel":"1","topCandidate":{"placeLocation":"geo:5.41,100.33"}}},
        \\{"startTime":"2025-07-15T09:00:00.000+06:00","endTime":"2025-12-31T00:00:00.000+06:00","visit":{"hierarchyLevel":"0","topCandidate":{"placeLocation":"geo:23.78,90.35"}}}]
    ;
    const stops = try import(a, json, try cities.load(a));
    try testing.expectEqual(@as(usize, 4), stops.len);
    try testing.expectEqualStrings("Dhaka", stops[0].place);
    try testing.expect(stops[0].home and stops[3].home);
    // The city's own coordinates, not the visit's.
    try testing.expectEqual(@as(f64, 23.710), stops[0].lat);
    try testing.expect(stops[1].hidden and !stops[2].hidden);
    try testing.expectEqual(Stop.Mode.flight, stops[1].mode);
    try testing.expectEqualStrings("Kuala Lumpur", stops[2].place);
    try testing.expectEqualStrings("2025-07-12", day.iso(a, stops[2].arrived));
}

test "named visits stay as they are" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    const stops = try import(a,
        \\[{"startTime":"2026-01-01T00:00:00.000+06:00","endTime":"2026-04-23T12:00:00.000+06:00","visit":{"topCandidate":{"placeLocation":"geo:23.69,90.46"}}},
        \\{"startTime":"2026-04-25T12:00:00.000+05:30","endTime":"2026-04-25T12:30:00.000+05:30","visit":{"topCandidate":{"placeLocation":"geo:7.874,80.651","name":"Dambulla","country":"LK"}}},
        \\{"startTime":"2026-04-25T15:00:00.000+05:30","endTime":"2026-04-27T09:00:00.000+05:30","visit":{"topCandidate":{"placeLocation":"geo:7.9568,80.7603","name":"Sigiriya","country":"LK"}}}]
    , try cities.load(a));
    try testing.expectEqual(@as(usize, 3), stops.len);
    try testing.expect(!stops[0].edited and stops[1].edited and !stops[1].hidden);
    try testing.expectEqualStrings("Sigiriya", stops[2].place);
    try testing.expectEqual(@as(f64, 7.9568), stops[2].lat);
}

test "Android and Takeout exports" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    const all = try cities.load(a);
    const android = try import(a,
        \\{"semanticSegments":[{"startTime":"2024-05-01T10:00:00.000+06:00","endTime":"2024-05-03T10:00:00.000+06:00","visit":{"hierarchyLevel":0,"topCandidate":{"placeLocation":{"latLng":"24.8990°, 91.8720°"}}}},
        \\{"startTime":"2024-05-03T10:00:00.000+06:00","endTime":"2024-05-03T12:00:00.000+06:00","timelinePath":[{"point":"24.4°, 91.0°","time":"2024-05-03T11:00:00.000+06:00"}]}],"rawSignals":[{"x":1}]}
    , all);
    try testing.expectEqualStrings("Sylhet", android[0].place);
    const takeout = try import(a,
        \\{"timelineObjects":[{"placeVisit":{"location":{"latitudeE7":214272000,"longitudeE7":919700000},"duration":{"startTimestamp":"2023-01-01T04:00:00Z","endTimestamp":"2023-01-02T04:00:00.5Z"}}}]}
    , all);
    try testing.expectEqualStrings("Cox's Bazar", takeout[0].place);
    try testing.expectError(error.NotTimeline, import(a, "{nope", all));
    try testing.expectError(error.NoVisits, import(a, "{}", all));
}
