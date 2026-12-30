// Turns stops into a film: what the camera, the vehicle and the captions do at any second.
const std = @import("std");
const geo = @import("geo.zig");
const Stop = @import("Stop.zig");

const Vec3 = geo.Vec3;
const lerp = geo.lerp;
const smooth = geo.smooth;

pub const Options = struct {
    /// Total seconds, or 0 for a natural pace.
    seconds: f64 = 0,
    /// How low the camera goes at a stop; coarse imagery needs it higher.
    stop_km: f64 = 130,
};

pub const Node = struct {
    place: []const u8,
    country: []const u8,
    at: Vec3,
    arrived: i64,
    left: i64,
    home: bool,
    photos: []const Stop.Photo = &.{},
    /// On screen from `t0` (arrival) to `t1` (departure).
    t0: f64 = 0,
    t1: f64 = 0,

    /// When photo `i` appears; the last one ends as the place does.
    pub fn photoAt(n: Node, i: usize) f64 {
        const lead = @min(0.7, (n.t1 - n.t0) * 0.15);
        return n.t0 + lead + (n.t1 - n.t0 - lead) * @as(f64, @floatFromInt(i)) / @as(f64, @floatFromInt(@max(1, n.photos.len)));
    }
};

pub const Leg = struct {
    mode: Stop.Mode,
    /// Evenly spaced along the ground.
    line: []const Vec3,
    km: f64,
    t0: f64 = 0,
    t1: f64 = 0,

    pub fn at(leg: Leg, s: f64) Vec3 {
        const x = std.math.clamp(s, 0, 1) * @as(f64, @floatFromInt(leg.line.len - 1));
        const i: usize = @min(@as(usize, @intFromFloat(x)), leg.line.len - 2);
        return geo.normalize(geo.lerpVec(leg.line[i], leg.line[i + 1], x - @as(f64, @floatFromInt(i))));
    }

    /// Height above the ground in Earth radii.
    pub fn lift(leg: Leg, s: f64) f64 {
        if (leg.mode != .flight) return 0;
        return @min(0.12, leg.km / geo.earth_km * 0.11) * @sin(std.math.pi * std.math.clamp(s, 0, 1));
    }

    pub fn above(leg: Leg, s: f64) Vec3 {
        return geo.scale(leg.at(s), 1 + leg.lift(s));
    }

    fn smoothed(leg: Leg, s: f64) Vec3 {
        if (leg.mode == .flight) return leg.at(s);
        const reach = 0.14 * @sin(std.math.pi * s);
        var sum: Vec3 = .{ 0, 0, 0 };
        var i: f64 = -3;
        while (i <= 3) : (i += 1) sum += leg.at(s + reach * i / 3);
        return geo.normalize(sum);
    }
};

pub const Camera = struct {
    target: Vec3,
    /// From the target, in Earth radii.
    distance: f64,
    pitch: f64 = 0,
    bearing: f64 = 0,

    pub fn eye(c: Camera) Vec3 {
        const f = c.frame();
        return c.target + geo.scale(f.back, c.distance);
    }

    /// Unit vectors: right, up and back (towards the camera).
    pub fn frame(c: Camera) struct { right: Vec3, up: Vec3, back: Vec3 } {
        const east, const north = geo.tangents(c.target);
        const ahead = geo.scale(north, @cos(c.bearing)) + geo.scale(east, @sin(c.bearing));
        const back = geo.scale(c.target, @cos(c.pitch)) - geo.scale(ahead, @sin(c.pitch));
        const up = geo.scale(c.target, @sin(c.pitch)) + geo.scale(ahead, @cos(c.pitch));
        return .{ .right = geo.cross(up, back), .up = up, .back = back };
    }
};

pub const Stats = struct { km: f64 = 0, flights: usize = 0, places: usize = 0, countries: []const []const u8 = &.{}, days_away: i64 = 0 };

pub const Moment = struct {
    camera: Camera,
    /// The leg being travelled and how far along it, 0 to 1.
    leg: ?usize = null,
    along: f64 = 0,
    /// The last place reached.
    node: usize = 0,
    /// How many places have been reached, 0 while the camera is still on its way to the first.
    reached: usize = 0,
    /// The place captioned, and how visibly.
    caption: usize = 0,
    caption_alpha: f64 = 0,
    /// The leg's own caption, between places.
    leg_alpha: f64 = 0,
    title_alpha: f64 = 0,
    outro_alpha: f64 = 0,
    km: f64 = 0,
    now: i64 = 0,
    time: f64 = 0,
};

pub const Film = struct {
    nodes: []const Node,
    legs: []const Leg,
    stats: Stats,
    intro: f64,
    outro: f64,
    duration: f64,
    stop_distance: f64,
    overview: Camera,

    pub fn moment(f: Film, time: f64) Moment {
        var m = f.at(time);
        m.time = std.math.clamp(time, 0, f.duration);
        return m;
    }

    fn at(f: Film, time: f64) Moment {
        const t = std.math.clamp(time, 0, f.duration);
        const first = f.nodes[0];
        const last_i = f.nodes.len - 1;

        if (t < first.t0) {
            const u = t / first.t0;
            const dive = smooth(0.25, 1, u);
            const p = geo.point(first.at);
            const start = geo.vec(.{ .lat = std.math.clamp(p.lat * 0.5 + 8, -40, 40), .lng = p.lng - 75 });
            const drift = geo.slerp(start, first.at, 0.35 * u + 0.65 * smooth(0, 0.85, u));
            return .{
                .camera = f.look(drift, logLerp(2.9, f.stop_distance, dive), time),
                .title_alpha = smooth(0.03, 0.15, u) * (1 - smooth(0.5, 0.68, u)),
                .caption_alpha = smooth(0.82, 0.98, u),
                .reached = @intFromBool(u > 0.8),
                .now = first.arrived,
            };
        }

        const end = f.nodes[last_i].t1;
        if (t >= end) {
            const u = (t - end) / f.outro;
            const pull = smooth(0, 0.6, u);
            var camera = f.look(geo.slerp(f.nodes[last_i].at, f.overview.target, pull), logLerp(f.stop_distance * 0.92, f.overview.distance, pull), time);
            camera.bearing *= 1 - pull;
            return .{
                .camera = camera,
                .node = last_i,
                .reached = last_i + 1,
                .caption = last_i,
                .caption_alpha = 1 - smooth(0, 0.12, u),
                .outro_alpha = smooth(0.4, 0.6, u),
                .km = f.stats.km,
                .now = f.nodes[last_i].left,
            };
        }

        var km: f64 = 0;
        for (f.legs, 0..) |leg, i| {
            const from = f.nodes[i];
            if (t < from.t1) return f.stay(i, t, time, km);
            if (t < leg.t1) {
                const u = (t - leg.t0) / (leg.t1 - leg.t0);
                const s = lerp(u * u * u * (u * (u * 6 - 15) + 10), smooth(0, 1, u), 0.4);
                const peak = @max(f.stop_distance * 1.12, std.math.clamp(leg.km * 1.45, 0, 13_000) / geo.earth_km);
                const rise = std.math.pow(f64, @sin(std.math.pi * u), 1.3);
                const base = lerp(f.stop_distance * 0.92, f.stop_distance, u);
                const arriving = smooth(0.86, 1, u);
                const to = f.nodes[i + 1];
                return .{
                    .camera = f.look(leg.smoothed(s), logLerp(base, peak, rise), time),
                    .leg = i,
                    .along = s,
                    .node = i,
                    .reached = i + 1,
                    .caption = if (u < 0.5) i else i + 1,
                    .caption_alpha = if (u < 0.5) 1 - smooth(0, 0.1, u) else arriving,
                    .leg_alpha = smooth(0.12, 0.24, u) * (1 - smooth(0.76, 0.86, u)),
                    .km = km + leg.km * s,
                    .now = from.left + @as(i64, @intFromFloat(@as(f64, @floatFromInt(@max(0, to.arrived - from.left))) * s)),
                };
            }
            km += leg.km;
        }
        return f.stay(last_i, t, time, km);
    }

    fn stay(f: Film, i: usize, t: f64, time: f64, km: f64) Moment {
        const node = f.nodes[i];
        const u = (t - node.t0) / @max(0.001, node.t1 - node.t0);
        return .{
            .camera = f.look(node.at, f.stop_distance * lerp(1, 0.92, smooth(0, 1, u)), time),
            .node = i,
            .reached = i + 1,
            .caption = i,
            .caption_alpha = 1,
            .km = km,
            .now = node.arrived + @as(i64, @intFromFloat(@as(f64, @floatFromInt(@max(0, node.left - node.arrived))) * u)),
        };
    }

    // Tilted near the ground, straight down from space, and never quite still.
    fn look(f: Film, target: Vec3, distance: f64, time: f64) Camera {
        _ = f;
        const height = distance * geo.earth_km;
        const near = 1 - std.math.clamp(@log(height / 150) / @log(7000.0 / 150.0), 0, 1);
        return .{
            .target = target,
            .distance = distance,
            .pitch = 0.88 * near,
            .bearing = 0.3 * near * @sin(time * 0.16),
        };
    }
};

fn logLerp(a: f64, b: f64, t: f64) f64 {
    return @exp(lerp(@log(a), @log(b), t));
}

/// Null with nothing to show. `stops` are in order; hidden ones are passed through.
pub fn direct(arena: std.mem.Allocator, stops: []const Stop, options: Options) !?Film {
    var nodes: std.ArrayList(Node) = .empty;
    var legs: std.ArrayList(Leg) = .empty;
    var track: std.ArrayList(geo.Point) = .empty;
    var mode: Stop.Mode = .auto;
    var longest: f64 = 0;
    var last_point: ?geo.Point = null;

    for (stops) |s| {
        const at = s.point();
        if (last_point) |p| {
            const km = p.km(at);
            if (km >= longest) {
                longest = km;
                mode = resolve(s.mode, km);
            }
            try track.appendSlice(arena, try Stop.parseRoute(arena, s.route));
        }
        if (s.hidden) {
            if (last_point != null) try track.append(arena, at);
            last_point = if (last_point == null) null else at;
            continue;
        }
        if (nodes.items.len > 0) {
            const prev = &nodes.items[nodes.items.len - 1];
            const same = std.mem.eql(u8, prev.place, s.place) and std.mem.eql(u8, prev.country, s.country);
            if (same or geo.angle(prev.at, geo.vec(at)) * geo.earth_km < 2) {
                prev.left = @max(prev.left, s.left);
                prev.photos = try std.mem.concat(arena, Stop.Photo, &.{ prev.photos, s.photos });
                track.clearRetainingCapacity();
                longest = 0;
                last_point = at;
                continue;
            }
            try legs.append(arena, try makeLeg(arena, geo.point(prev.at), track.items, at, mode));
        }
        try nodes.append(arena, .{ .place = s.place, .country = s.country, .at = geo.vec(at), .arrived = s.arrived, .left = s.left, .home = s.home, .photos = s.photos });
        track.clearRetainingCapacity();
        longest = 0;
        last_point = at;
    }
    if (nodes.items.len == 0) return null;

    var film: Film = .{
        .nodes = nodes.items,
        .legs = legs.items,
        .stats = try stats(arena, nodes.items, legs.items),
        .intro = 5,
        .outro = 6,
        .duration = 0,
        .stop_distance = options.stop_km / geo.earth_km,
        .overview = overview(nodes.items),
    };

    var natural: f64 = 0;
    for (nodes.items) |n| natural += stayTime(n);
    for (legs.items) |l| natural += travelTime(l);
    const edges = film.intro + film.outro;
    const pace = if (options.seconds > 0) @max(0.05, (@max(options.seconds, edges + 4) - edges) / natural) else 1;

    var t = film.intro;
    for (nodes.items, 0..) |*n, i| {
        n.t0 = t;
        t += stayTime(n.*) * pace;
        n.t1 = t;
        if (i == legs.items.len) break;
        legs.items[i].t0 = t;
        t += travelTime(legs.items[i]) * pace;
        legs.items[i].t1 = t;
    }
    film.duration = t + film.outro;
    return film;
}

fn resolve(mode: Stop.Mode, km: f64) Stop.Mode {
    if (mode != .auto) return mode;
    return if (km > 500) .flight else .car;
}

fn stayTime(n: Node) f64 {
    if (n.photos.len > 0) return 0.7 + 2.2 * @as(f64, @floatFromInt(n.photos.len));
    if (n.home) return 0.9;
    const days = @as(f64, @floatFromInt(@max(0, n.left - n.arrived))) / std.time.s_per_day;
    return 1.7 + @min(1.0, 0.3 * @log2(1 + days));
}

fn travelTime(l: Leg) f64 {
    return std.math.clamp(1.9 + 0.62 * @log2(1 + l.km / 60), 2, 6);
}

fn makeLeg(arena: std.mem.Allocator, a: geo.Point, track: []const geo.Point, b: geo.Point, mode: Stop.Mode) !Leg {
    var corners: std.ArrayList(Vec3) = .empty;
    try corners.append(arena, geo.vec(a));
    if (mode != .flight) for (track) |p| try corners.append(arena, geo.vec(p));
    try corners.append(arena, geo.vec(b));

    var total: f64 = 0;
    for (corners.items[0 .. corners.items.len - 1], corners.items[1..]) |p, q| total += geo.angle(p, q);

    const line = try arena.alloc(Vec3, 129);
    var seg: usize = 0;
    var before: f64 = 0;
    for (line, 0..) |*out, i| {
        const want = total * @as(f64, @floatFromInt(i)) / @as(f64, @floatFromInt(line.len - 1));
        var len = geo.angle(corners.items[seg], corners.items[seg + 1]);
        while (before + len < want and seg + 2 < corners.items.len) {
            before += len;
            seg += 1;
            len = geo.angle(corners.items[seg], corners.items[seg + 1]);
        }
        out.* = geo.slerp(corners.items[seg], corners.items[seg + 1], if (len < 1e-12) 0 else std.math.clamp((want - before) / len, 0, 1));
    }
    if (mode != .flight and corners.items.len > 3) soften(line);
    return .{ .mode = mode, .line = line, .km = total * geo.earth_km };
}

// Rounds the corners sparse location fixes leave.
fn soften(line: []Vec3) void {
    for (0..3) |_| {
        var prev = line[0];
        for (1..line.len - 1) |i| {
            const cur = line[i];
            line[i] = geo.normalize(prev + cur + cur + line[i + 1]);
            prev = cur;
        }
    }
}

fn stats(arena: std.mem.Allocator, nodes: []const Node, legs: []const Leg) !Stats {
    var out: Stats = .{};
    for (legs) |l| {
        out.km += l.km;
        out.flights += @intFromBool(l.mode == .flight);
    }
    var countries: std.ArrayList([]const u8) = .empty;
    for (nodes, 0..) |n, i| {
        if (!n.home) out.days_away += @max(1, @divFloor(n.left, std.time.s_per_day) - @divFloor(n.arrived, std.time.s_per_day));
        if (n.country.len > 0) for (countries.items) |c| {
            if (std.mem.eql(u8, c, n.country)) break;
        } else try countries.append(arena, n.country);
        for (nodes[0..i]) |m| {
            if (std.mem.eql(u8, m.place, n.place) and std.mem.eql(u8, m.country, n.country)) break;
        } else out.places += 1;
    }
    out.countries = countries.items;
    return out;
}

fn overview(nodes: []const Node) Camera {
    var sum: Vec3 = .{ 0, 0, 0 };
    for (nodes) |n| sum += n.at;
    var center = if (geo.length(sum) < 0.05) nodes[0].at else geo.normalize(sum);
    // Walk towards the farthest place: an approximate smallest enclosing circle.
    var step: f64 = 0.5;
    var spread: f64 = 0;
    for (0..40) |_| {
        var far = center;
        spread = 0;
        for (nodes) |n| {
            const w = geo.angle(center, n.at);
            if (w > spread) {
                spread = w;
                far = n.at;
            }
        }
        center = geo.slerp(center, far, step * 0.5);
        step *= 0.88;
    }
    return .{ .target = center, .distance = std.math.clamp(spread * 4.6, 0.35, 3.2) };
}

const testing = std.testing;

fn testStops() [4]Stop {
    const d = std.time.s_per_day;
    return .{
        .{ .place = "Dhaka", .country = "BD", .lat = 23.71, .lng = 90.41, .arrived = 0, .left = 10 * d, .home = true },
        .{ .place = "Bangkok", .country = "TH", .lat = 13.68, .lng = 100.75, .arrived = 10 * d, .left = 10 * d, .hidden = true },
        .{ .place = "Kuala Lumpur", .country = "MY", .lat = 3.14, .lng = 101.69, .arrived = 11 * d, .left = 13 * d },
        .{ .place = "Dhaka", .country = "BD", .lat = 23.71, .lng = 90.41, .arrived = 14 * d, .left = 20 * d, .home = true },
    };
}

test "a film visits every shown stop, at any length" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    const film = (try direct(a, &testStops(), .{})).?;
    try testing.expectEqual(@as(usize, 3), film.nodes.len);
    try testing.expectEqual(Stop.Mode.flight, film.legs[0].mode);
    try testing.expectEqual(@as(usize, 2), film.stats.places);
    try testing.expectEqual(@as(usize, 2), film.stats.countries.len);
    try testing.expectEqual(@as(usize, 1), film.moment(film.nodes[1].t0 + 0.1).node);
    const timed = (try direct(a, &testStops(), .{ .seconds = 30 })).?;
    try testing.expectApproxEqAbs(30, timed.duration, 1e-6);
    try testing.expectEqual(@as(?Film, null), try direct(a, &.{}, .{}));
}

test "photos make a stay longer and fill it in order" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    var stops = testStops();
    const plain = (try direct(a, &stops, .{})).?;
    stops[2].photos = &.{ .{ .id = 1, .width = 4, .height = 3 }, .{ .id = 2, .width = 3, .height = 4 } };
    const n = (try direct(a, &stops, .{})).?.nodes[1];
    try testing.expect(n.t1 - n.t0 > plain.nodes[1].t1 - plain.nodes[1].t0 + 2);
    try testing.expect(n.t0 < n.photoAt(0) and n.photoAt(0) < n.photoAt(1) and n.photoAt(1) < n.t1);
    try testing.expectApproxEqAbs(n.t1, n.photoAt(2), 1e-9);
}

test "the camera never jumps" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    var stops = testStops();
    stops[3].mode = .car;
    stops[3].route = "6.0,101.0;13.0,100.0;20.0,95.0";
    const film = (try direct(arena.allocator(), &stops, .{})).?;
    var prev = film.moment(0);
    var t: f64 = 0;
    while (t < film.duration) : (t += 1.0 / 240.0) {
        const m = film.moment(t);
        const height = @max(m.camera.distance, prev.camera.distance);
        try testing.expect(geo.angle(m.camera.target, prev.camera.target) < 0.04 * height);
        try testing.expect(@abs(@log(m.camera.distance / prev.camera.distance)) < 0.04);
        try testing.expect(m.km >= prev.km - 1e-6);
        prev = m;
    }
}
