const std = @import("std");

pub const earth_km = 6371.0;
const rad = std.math.pi / 180.0;

pub const Point = struct {
    lat: f64,
    lng: f64,

    pub fn valid(p: Point) bool {
        return @abs(p.lat) <= 90 and @abs(p.lng) <= 180;
    }

    pub fn km(a: Point, b: Point) f64 {
        return angle(vec(a), vec(b)) * earth_km;
    }
};

pub const Vec3 = @Vector(3, f64);

pub fn vec(p: Point) Vec3 {
    const c = @cos(p.lat * rad);
    return .{ c * @cos(p.lng * rad), c * @sin(p.lng * rad), @sin(p.lat * rad) };
}

pub fn point(v: Vec3) Point {
    const n = normalize(v);
    return .{ .lat = std.math.asin(std.math.clamp(n[2], -1, 1)) / rad, .lng = std.math.atan2(n[1], n[0]) / rad };
}

pub fn dot(a: Vec3, b: Vec3) f64 {
    return @reduce(.Add, a * b);
}

pub fn cross(a: Vec3, b: Vec3) Vec3 {
    return .{ a[1] * b[2] - a[2] * b[1], a[2] * b[0] - a[0] * b[2], a[0] * b[1] - a[1] * b[0] };
}

pub fn scale(a: Vec3, k: f64) Vec3 {
    return a * @as(Vec3, @splat(k));
}

pub fn length(a: Vec3) f64 {
    return @sqrt(dot(a, a));
}

pub fn normalize(a: Vec3) Vec3 {
    const l = length(a);
    return if (l < 1e-12) .{ 1, 0, 0 } else scale(a, 1 / l);
}

pub fn angle(a: Vec3, b: Vec3) f64 {
    return std.math.atan2(length(cross(a, b)), dot(a, b));
}

pub fn slerp(a: Vec3, b: Vec3, t: f64) Vec3 {
    const w = angle(a, b);
    const s = @sin(w);
    if (s < 1e-9) return normalize(a + scale(b - a, t));
    return scale(a, @sin((1 - t) * w) / s) + scale(b, @sin(t * w) / s);
}

/// Local east and north at `up`.
pub fn tangents(up: Vec3) [2]Vec3 {
    const flat: Vec3 = .{ -up[1], up[0], 0 };
    const east = if (length(flat) < 1e-9) Vec3{ 0, 1, 0 } else normalize(flat);
    return .{ east, cross(up, east) };
}

pub fn lerp(a: f64, b: f64, t: f64) f64 {
    return a + (b - a) * t;
}

pub fn lerpVec(a: Vec3, b: Vec3, t: f64) Vec3 {
    return a + scale(b - a, t);
}

pub fn smooth(edge0: f64, edge1: f64, x: f64) f64 {
    const t = std.math.clamp((x - edge0) / (edge1 - edge0), 0, 1);
    return t * t * (3 - 2 * t);
}

/// Ramer-Douglas-Peucker, with the tolerance in kilometres.
pub fn simplify(arena: std.mem.Allocator, points: []const Point, tolerance: f64) ![]const Point {
    if (points.len < 3) return points;
    const keep = try arena.alloc(bool, points.len);
    @memset(keep, false);
    keep[0] = true;
    keep[points.len - 1] = true;
    var stack: std.ArrayList([2]usize) = .empty;
    try stack.append(arena, .{ 0, points.len - 1 });
    while (stack.pop()) |span| {
        var worst: f64 = 0;
        var at: usize = 0;
        for (span[0] + 1..span[1]) |i| {
            const d = offLine(points[span[0]], points[span[1]], points[i]);
            if (d > worst) {
                worst = d;
                at = i;
            }
        }
        if (worst <= tolerance) continue;
        keep[at] = true;
        try stack.append(arena, .{ span[0], at });
        try stack.append(arena, .{ at, span[1] });
    }
    var out: std.ArrayList(Point) = .empty;
    for (points, keep) |p, k| if (k) try out.append(arena, p);
    return out.items;
}

fn offLine(a: Point, b: Point, p: Point) f64 {
    const k = @cos(a.lat * rad);
    const bx = (b.lng - a.lng) * k;
    const by = b.lat - a.lat;
    const px = (p.lng - a.lng) * k;
    const py = p.lat - a.lat;
    const l = bx * bx + by * by;
    const t = if (l == 0) 0 else std.math.clamp((px * bx + py * by) / l, 0, 1);
    return std.math.hypot(px - bx * t, py - by * t) * rad * earth_km;
}

test "distances and slerp" {
    const dhaka: Point = .{ .lat = 23.71, .lng = 90.41 };
    const kl: Point = .{ .lat = 3.14, .lng = 101.69 };
    try std.testing.expectApproxEqAbs(2590, dhaka.km(kl), 30);
    const mid = slerp(vec(dhaka), vec(kl), 0.5);
    try std.testing.expectApproxEqAbs(1, length(mid), 1e-9);
    try std.testing.expectApproxEqAbs(angle(vec(dhaka), mid), angle(mid, vec(kl)), 1e-9);
    const back = point(vec(dhaka));
    try std.testing.expectApproxEqAbs(dhaka.lng, back.lng, 1e-9);
}

test "simplify drops points on the line" {
    var arena: std.heap.ArenaAllocator = .init(std.testing.allocator);
    defer arena.deinit();
    const got = try simplify(arena.allocator(), &.{
        .{ .lat = 0, .lng = 0 }, .{ .lat = 0.001, .lng = 1 }, .{ .lat = 0, .lng = 2 }, .{ .lat = 2, .lng = 2 },
    }, 1);
    try std.testing.expectEqual(@as(usize, 3), got.len);
}
