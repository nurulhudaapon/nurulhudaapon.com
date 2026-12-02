//! Lossy WebP encoding with libwebp.
const std = @import("std");

extern fn WebPEncodeRGBA(rgba: [*]const u8, width: c_int, height: c_int, stride: c_int, quality: f32, output: *?[*]u8) usize;
extern fn WebPFree(ptr: ?*anyopaque) void;

// The freestanding libc ziex links has no libm; libwebp only needs `pow`.
comptime {
    if (@import("builtin").os.tag == .freestanding) @export(&pow, .{ .name = "pow", .linkage = .weak });
}

fn pow(x: f64, y: f64) callconv(.c) f64 {
    return std.math.pow(f64, x, y);
}

/// `rgba` is `width * height` 8-bit RGBA pixels; `quality` is 0–100.
pub fn encodeRgba(gpa: std.mem.Allocator, rgba: []const u8, width: u32, height: u32, quality: f32) ![]u8 {
    if (width == 0 or height == 0 or rgba.len != @as(usize, width) * height * 4) return error.InvalidImage;
    var out: ?[*]u8 = null;
    const len = WebPEncodeRGBA(rgba.ptr, @intCast(width), @intCast(height), @intCast(width * 4), quality, &out);
    const bytes = out orelse return error.EncodeFailed;
    defer WebPFree(bytes);
    if (len == 0) return error.EncodeFailed;
    return gpa.dupe(u8, bytes[0..len]);
}
