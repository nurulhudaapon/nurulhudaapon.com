//! Lossy AVIF encoding with libavif and libaom.
const std = @import("std");

extern fn zx_avif_encode(rgba: [*]const u8, width: u32, height: u32, quality: c_int, speed: c_int, out: *?[*]u8, out_len: *usize) c_int;
extern fn zx_avif_free(data: ?[*]u8, len: usize) void;

/// `rgba` is `width * height` 8-bit RGBA pixels; `quality` is 0–100 and `speed` 0–10 (fastest).
pub fn encodeRgba(gpa: std.mem.Allocator, rgba: []const u8, width: u32, height: u32, quality: u8, speed: u8) ![]u8 {
    if (width == 0 or height == 0 or rgba.len != @as(usize, width) * height * 4) return error.InvalidImage;
    var out: ?[*]u8 = null;
    var len: usize = 0;
    const result = zx_avif_encode(rgba.ptr, width, height, quality, speed, &out, &len);
    defer zx_avif_free(out, len);
    const bytes = out orelse return error.EncodeFailed;
    if (result != 0 or len == 0) return error.EncodeFailed;
    return gpa.dupe(u8, bytes[0..len]);
}

// The worker's freestanding libc lacks these; only `pow` is reached when encoding a still image.
comptime {
    if (@import("builtin").os.tag == .freestanding) for (.{
        .{ "pow", &pow },     .{ "fopen", &fopen }, .{ "fscanf", &fscanf }, .{ "fgetc", &fgetc },
        .{ "ungetc", &ungetc }, .{ "fread", &fread }, .{ "feof", &feof },   .{ "fseek", &fseek },
        .{ "time", &time },
    }) |e| @export(e[1], .{ .name = e[0], .linkage = .weak });
}

fn pow(x: f64, y: f64) callconv(.c) f64 {
    return std.math.pow(f64, x, y);
}
fn fopen(_: [*:0]const u8, _: [*:0]const u8) callconv(.c) ?*anyopaque {
    return null;
}
fn fscanf(_: ?*anyopaque, _: [*:0]const u8, _: ?*anyopaque) callconv(.c) c_int {
    return -1;
}
fn fgetc(_: ?*anyopaque) callconv(.c) c_int {
    return -1;
}
fn ungetc(_: c_int, _: ?*anyopaque) callconv(.c) c_int {
    return -1;
}
fn fread(_: ?*anyopaque, _: usize, _: usize, _: ?*anyopaque) callconv(.c) usize {
    return 0;
}
fn feof(_: ?*anyopaque) callconv(.c) c_int {
    return 1;
}
fn fseek(_: ?*anyopaque, _: c_long, _: c_int) callconv(.c) c_int {
    return -1;
}
fn time(t: ?*i64) callconv(.c) i64 {
    if (t) |p| p.* = 0;
    return 0;
}
