// Image encoders for the post editor, in their own worker so the preview worker stays small.
const std = @import("std");
const webp = @import("webp");
const avif = @import("avif");

/// `quality` is 0–100.
pub fn encodeWebp(gpa: std.mem.Allocator, rgba: []const u8, width: u32, height: u32, quality: f32) error{EncodeFailed}![]u8 {
    return webp.encodeRgba(gpa, rgba, width, height, quality) catch |err| failed(err);
}

/// `quality` is 0–100.
pub fn encodeAvif(gpa: std.mem.Allocator, rgba: []const u8, width: u32, height: u32, quality: u8) error{EncodeFailed}![]u8 {
    return avif.encodeRgba(gpa, rgba, width, height, quality, 8) catch |err| failed(err);
}

fn failed(err: anyerror) error{EncodeFailed} {
    std.log.err("image: {t}", .{err});
    return error.EncodeFailed;
}
