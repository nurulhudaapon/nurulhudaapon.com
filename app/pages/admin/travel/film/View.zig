// A camera at a frame size: projects points on or above the globe to pixels.
const std = @import("std");
const geo = @import("../../../../travel/geo.zig");
const Film = @import("../../../../travel/Film.zig");
const Camera = Film.Camera;
const Vec3 = geo.Vec3;
const View = @This();

/// Half the field of view across the shorter side.
const half_fov = 0.31;

eye: Vec3,
right: Vec3,
up: Vec3,
back: Vec3,
camera: Camera,
width: f64,
height: f64,
/// Pixels per unit of tangent.
focal: f64,

pub const Pixel = struct { x: f64, y: f64 };

pub fn init(camera: Camera, width: u32, height: u32) View {
    const f = camera.frame();
    const w: f64 = @floatFromInt(width);
    const h: f64 = @floatFromInt(height);
    return .{
        .eye = camera.eye(),
        .right = f.right,
        .up = f.up,
        .back = f.back,
        .camera = camera,
        .width = w,
        .height = h,
        .focal = @min(w, h) / 2 / @tan(half_fov),
    };
}

/// Null when behind the camera or the globe.
pub fn project(v: View, p: Vec3) ?Pixel {
    if (v.hidden(p)) return null;
    const d = p - v.eye;
    const depth = -geo.dot(d, v.back);
    if (depth < 1e-6) return null;
    return .{
        .x = v.width / 2 + geo.dot(d, v.right) / depth * v.focal,
        .y = v.height / 2 - geo.dot(d, v.up) / depth * v.focal,
    };
}

fn hidden(v: View, p: Vec3) bool {
    const d = p - v.eye;
    const along = -geo.dot(v.eye, d) / geo.dot(d, d);
    if (along <= 0 or along >= 0.99999) return false;
    const closest = v.eye + geo.scale(d, along);
    return geo.dot(closest, closest) < 0.99999;
}

pub fn heightKm(v: View) f64 {
    return v.camera.distance * geo.earth_km;
}
