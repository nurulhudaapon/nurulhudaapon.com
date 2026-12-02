//! Platform-free image helpers: crop geometry for `ImageTools`, GIF metadata
//! stripping and placeholder encoding.
const std = @import("std");
const Allocator = std.mem.Allocator;

/// A crop in normalized coordinates (0–1) of the rotated image.
pub const Rect = struct {
    x: f64 = 0,
    y: f64 = 0,
    w: f64 = 1,
    h: f64 = 1,

    pub const full: Rect = .{};
    pub const min_size = 0.05;

    /// The largest centered crop of `aspect` (width / height, in pixels) in a
    /// `width` × `height` image; the whole image when `aspect` is null.
    pub fn fit(aspect: ?f64, width: f64, height: f64) Rect {
        const a = aspect orelse return full;
        const ratio = a * height / width;
        const w = @min(1, ratio);
        const h = w / ratio;
        return .{ .x = (1 - w) / 2, .y = (1 - h) / 2, .w = w, .h = h };
    }

    /// `r` moved by (`dx`, `dy`) and kept inside the image.
    pub fn moved(r: Rect, dx: f64, dy: f64) Rect {
        return .{ .x = std.math.clamp(r.x + dx, 0, 1 - r.w), .y = std.math.clamp(r.y + dy, 0, 1 - r.h), .w = r.w, .h = r.h };
    }

    /// `r` with corner `corner` dragged by (`dx`, `dy`), the opposite corner fixed.
    /// `ratio` is the crop's width / height in normalized units, when locked.
    pub fn resized(r: Rect, corner: Corner, dx: f64, dy: f64, ratio: ?f64) Rect {
        const sx: f64 = if (corner == .ne or corner == .se) 1 else -1;
        const sy: f64 = if (corner == .sw or corner == .se) 1 else -1;
        const ax = if (sx > 0) r.x else r.x + r.w;
        const ay = if (sy > 0) r.y else r.y + r.h;
        const max_w = if (sx > 0) 1 - ax else ax;
        const max_h = if (sy > 0) 1 - ay else ay;
        var w = (if (sx > 0) r.w + dx else r.w - dx);
        var h = (if (sy > 0) r.h + dy else r.h - dy);
        if (ratio) |k| {
            if (@abs(dx) < @abs(dy) * k) w = h * k;
            w = @min(@max(w, min_size, min_size * k), max_w, max_h * k);
            h = w / k;
        } else {
            w = std.math.clamp(w, min_size, max_w);
            h = std.math.clamp(h, min_size, max_h);
        }
        return .{ .x = if (sx > 0) ax else ax - w, .y = if (sy > 0) ay else ay - h, .w = w, .h = h };
    }
};

pub const Corner = enum { nw, ne, sw, se };

/// Output size of `crop` from a `width` × `height` image, at most `max_width` wide.
pub fn outputSize(width: u32, height: u32, crop: Rect, max_width: u32) [2]u32 {
    const cw = @max(1, crop.w * @as(f64, @floatFromInt(width)));
    const ch = @max(1, crop.h * @as(f64, @floatFromInt(height)));
    const scale = @min(1, @as(f64, @floatFromInt(max_width)) / cw);
    return .{ @intFromFloat(@max(1, @round(cw * scale))), @intFromFloat(@max(1, @round(ch * scale))) };
}

/// Scales `width` × `height` so its longer side is at most `limit`.
pub fn fitWithin(width: u32, height: u32, limit: u32) [2]u32 {
    const long = @max(width, height);
    if (long <= limit) return .{ width, height };
    const scale = @as(f64, @floatFromInt(limit)) / @as(f64, @floatFromInt(long));
    return .{
        @intFromFloat(@max(1, @round(@as(f64, @floatFromInt(width)) * scale))),
        @intFromFloat(@max(1, @round(@as(f64, @floatFromInt(height)) * scale))),
    };
}

/// True when every pixel of 8-bit RGBA `rgba` is fully opaque.
pub fn isOpaque(rgba: []const u8) bool {
    var i: usize = 3;
    while (i < rgba.len) : (i += 4) if (rgba[i] != 255) return false;
    return true;
}

pub fn dataUrl(a: Allocator, mime: []const u8, bytes: []const u8) ![]u8 {
    const enc = std.base64.standard.Encoder;
    const prefix = try std.fmt.allocPrint(a, "data:{s};base64,", .{mime});
    defer a.free(prefix);
    const out = try a.alloc(u8, prefix.len + enc.calcSize(bytes.len));
    @memcpy(out[0..prefix.len], prefix);
    _ = enc.encode(out[prefix.len..], bytes);
    return out;
}

/// `gif` without comments and application extensions other than animation
/// looping, which is where XMP and other metadata live.
pub fn stripGif(a: Allocator, gif: []const u8) ![]u8 {
    if (gif.len < 13 or !(std.mem.eql(u8, gif[0..6], "GIF87a") or std.mem.eql(u8, gif[0..6], "GIF89a"))) return error.InvalidGif;
    var out: std.ArrayList(u8) = .empty;
    errdefer out.deinit(a);
    var i: usize = 13 + colorTableLen(gif[10]);
    if (i > gif.len) return error.InvalidGif;
    try out.appendSlice(a, gif[0..i]);
    while (true) {
        if (i >= gif.len) return error.InvalidGif;
        switch (gif[i]) {
            0x3B => {
                try out.append(a, 0x3B);
                return out.toOwnedSlice(a);
            },
            0x2C => {
                if (i + 11 > gif.len) return error.InvalidGif;
                const end = try subBlocksEnd(gif, i + 11 + colorTableLen(gif[i + 9]));
                try out.appendSlice(a, gif[i..end]);
                i = end;
            },
            0x21 => {
                if (i + 2 > gif.len) return error.InvalidGif;
                const end = try subBlocksEnd(gif, i + 2);
                if (keepExtension(gif[i + 1], gif[i + 2 .. end])) try out.appendSlice(a, gif[i..end]);
                i = end;
            },
            else => return error.InvalidGif,
        }
    }
}

fn colorTableLen(flags: u8) usize {
    return if (flags & 0x80 != 0) 3 * (@as(usize, 2) << @intCast(flags & 7)) else 0;
}

/// Index just past the sub-block chain starting at `start`.
fn subBlocksEnd(gif: []const u8, start: usize) !usize {
    var i = start;
    while (true) {
        if (i >= gif.len) return error.InvalidGif;
        const n = gif[i];
        i += 1 + n;
        if (n == 0) return i;
    }
}

fn keepExtension(label: u8, blocks: []const u8) bool {
    return switch (label) {
        0xF9, 0x01 => true,
        0xFF => blocks.len >= 12 and blocks[0] == 11 and
            (std.mem.eql(u8, blocks[1..12], "NETSCAPE2.0") or std.mem.eql(u8, blocks[1..12], "ANIMEXTS1.0")),
        else => false,
    };
}

const testing = std.testing;

fn expectRect(want: Rect, got: Rect) !void {
    inline for (.{ "x", "y", "w", "h" }) |f| try testing.expectApproxEqAbs(@field(want, f), @field(got, f), 1e-9);
}

test "fit centers the largest crop of an aspect" {
    try expectRect(.{ .x = 0, .y = 0.125, .w = 1, .h = 0.75 }, Rect.fit(4.0 / 3.0, 400, 400));
    try expectRect(.{ .x = 0.125, .y = 0, .w = 0.75, .h = 1 }, Rect.fit(1, 400, 300));
    try expectRect(Rect.full, Rect.fit(null, 10, 20));
}

test "moving keeps the crop inside the image" {
    const r: Rect = .{ .x = 0.5, .y = 0.5, .w = 0.4, .h = 0.4 };
    try expectRect(.{ .x = 0.6, .y = 0, .w = 0.4, .h = 0.4 }, r.moved(0.3, -0.9));
}

test "resizing a corner keeps the opposite corner and the ratio" {
    const r: Rect = .{ .x = 0.2, .y = 0.2, .w = 0.4, .h = 0.4 };
    try expectRect(.{ .x = 0.2, .y = 0.2, .w = 0.5, .h = 0.5 }, r.resized(.se, 0.1, 0.05, 1));
    try expectRect(.{ .x = 0.1, .y = 0.2, .w = 0.5, .h = 0.3 }, r.resized(.sw, -0.1, -0.1, null));
    // Clamped by the top edge, so the width follows the ratio.
    try expectRect(.{ .x = 0.2, .y = 0, .w = 0.3, .h = 0.6 }, r.resized(.ne, -0.1, -0.5, 0.5));
    // The dominant axis drives a locked ratio, so it can shrink too.
    try expectRect(.{ .x = 0.2, .y = 0.2, .w = 0.3, .h = 0.3 }, r.resized(.se, -0.1, 0, 1));
    // Never smaller than the minimum.
    const tiny = r.resized(.nw, 0.5, 0.5, null);
    try testing.expectApproxEqAbs(Rect.min_size, tiny.w, 1e-9);
    try testing.expectApproxEqAbs(0.6 - Rect.min_size, tiny.x, 1e-9);
}

test "output size follows the crop and the width limit" {
    try testing.expectEqual([2]u32{ 1600, 900 }, outputSize(4000, 3000, .{ .w = 1, .h = 0.5625 * 4.0 / 3.0 }, 1600));
    try testing.expectEqual([2]u32{ 300, 200 }, outputSize(600, 400, .{ .w = 0.5, .h = 0.5 }, 1600));
    try testing.expectEqual([2]u32{ 16, 9 }, fitWithin(1600, 900, 16));
    try testing.expectEqual([2]u32{ 10, 12 }, fitWithin(10, 12, 16));
}

test "opacity and data URLs" {
    try testing.expect(isOpaque(&.{ 1, 2, 3, 255, 4, 5, 6, 255 }));
    try testing.expect(!isOpaque(&.{ 1, 2, 3, 255, 4, 5, 6, 254 }));
    const url = try dataUrl(testing.allocator, "image/webp", "hi");
    defer testing.allocator.free(url);
    try testing.expectEqualStrings("data:image/webp;base64,aGk=", url);
}

test "stripGif drops comments and XMP but keeps frames and looping" {
    const header = "GIF89a" ++ "\x01\x00\x01\x00" ++ "\x80\x00\x00" ++ "\x00\x00\x00\xff\xff\xff";
    const loop = "\x21\xff\x0bNETSCAPE2.0\x03\x01\x00\x00\x00";
    const xmp = "\x21\xff\x0bXMP DataXMP\x05<x:a>\x00";
    const comment = "\x21\xfe\x08lat=12.3\x00";
    const gce = "\x21\xf9\x04\x00\x00\x00\x00\x00";
    const frame = "\x2c\x00\x00\x00\x00\x01\x00\x01\x00\x00" ++ "\x02\x02\x44\x01\x00";
    const gif = header ++ loop ++ xmp ++ comment ++ gce ++ frame ++ "\x3b";
    const out = try stripGif(testing.allocator, gif);
    defer testing.allocator.free(out);
    try testing.expectEqualSlices(u8, header ++ loop ++ gce ++ frame ++ "\x3b", out);
    try testing.expectError(error.InvalidGif, stripGif(testing.allocator, gif[0 .. gif.len - 4]));
    try testing.expectError(error.InvalidGif, stripGif(testing.allocator, "PNG"));
}
