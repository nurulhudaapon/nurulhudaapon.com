const std = @import("std");
const zx = @import("zx");
const lunasvg = @import("lunasvg");

const url = "https://avatars.githubusercontent.com/nurulhudaapon?s=512";
const color_key = "github-avatar";
const gray_key = "github-avatar-gray";

pub fn fetch(arena: std.mem.Allocator, io: std.Io) ![]const u8 {
    const kv = zx.kv.scoped(.avatar);
    if (try kv.get(arena, color_key)) |cached| {
        // Drop UTF-8-mangled or otherwise invalid entries and refetch.
        if (mime(cached) != null) return cached;
        std.log.warn("avatar: ignoring invalid cached image ({d} bytes)", .{cached.len});
        kv.delete(color_key) catch {};
    }

    var client: zx.http.Client = .{ .io = io, .allocator = arena };
    defer client.deinit();
    const response = try client.fetch(.{
        .url = url,
        .headers = &.{
            .{ .name = "User-Agent", .value = "nurulhudaapon.com" },
            .{ .name = "Accept", .value = "image/*" },
        },
        .timeout = .{ .duration = .{ .raw = .fromMilliseconds(15_000), .clock = .awake } },
    });
    defer response.deinit(arena);
    if (response.status.class() != .success) {
        std.log.warn("avatar: fetch failed status={d}", .{@backingInt(response.status)});
        return error.NetworkError;
    }
    if (mime(response.body) == null) {
        std.log.warn("avatar: fetch returned non-image body ({d} bytes)", .{response.body.len});
        return error.InvalidResponse;
    }

    try kv.put(color_key, response.body, .{});
    return try arena.dupe(u8, response.body);
}

/// Color avatar as PNG (converts JPEG from GitHub when needed). Used by `/og/avatar.png`.
pub fn png(arena: std.mem.Allocator, io: std.Io) ![]const u8 {
    const color = try fetch(arena, io);
    if (mime(color) == .png) return color;
    return toPng(arena, color);
}

// Falls back to a color PNG when it can't be desaturated.
pub fn gray(arena: std.mem.Allocator, io: std.Io) ![]const u8 {
    const kv = zx.kv.scoped(.avatar);
    if (try kv.get(arena, gray_key)) |cached| {
        if (mime(cached) == .png) return cached;
        std.log.warn("avatar: ignoring invalid cached gray image ({d} bytes)", .{cached.len});
        kv.delete(gray_key) catch {};
    }

    const color = try fetch(arena, io);
    const out = grayscale(arena, color) catch |err| {
        std.log.warn("avatar: grayscale failed ({s}), using color png", .{@errorName(err)});
        return toPng(arena, color);
    };
    try kv.put(gray_key, out, .{});
    return out;
}

/// Always a PNG data URI so LunaSVG can embed it in OG cards.
pub fn dataUri(arena: std.mem.Allocator, io: std.Io) ![]const u8 {
    const bytes = try gray(arena, io);
    return encodeDataUri(arena, .png, bytes);
}

pub fn contentType(bytes: []const u8) zx.server.Response.ContentType {
    return switch (mime(bytes) orelse .png) {
        .png => .@"image/png",
        .jpeg => .@"image/jpeg",
        .webp => .@"image/webp",
    };
}

const Mime = enum {
    png,
    jpeg,
    webp,

    fn name(m: Mime) []const u8 {
        return switch (m) {
            .png => "image/png",
            .jpeg => "image/jpeg",
            .webp => "image/webp",
        };
    }
};

fn mime(bytes: []const u8) ?Mime {
    if (std.mem.startsWith(u8, bytes, "\x89PNG")) return .png;
    if (std.mem.startsWith(u8, bytes, "\xff\xd8\xff")) return .jpeg;
    if (std.mem.startsWith(u8, bytes, "RIFF")) return .webp;
    return null;
}

fn encodeDataUri(allocator: std.mem.Allocator, m: Mime, bytes: []const u8) ![]u8 {
    const Encoder = std.base64.standard.Encoder;
    const prefix = try allocator.print("data:{s};base64,", .{m.name()});
    defer allocator.free(prefix);
    const out = try allocator.alloc(u8, prefix.len + Encoder.calcSize(bytes.len));
    @memcpy(out[0..prefix.len], prefix);
    _ = Encoder.encode(out[prefix.len..], bytes);
    return out;
}

fn toPng(allocator: std.mem.Allocator, bytes: []const u8) ![]u8 {
    if (mime(bytes) == .png) return try allocator.dupe(u8, bytes);
    return renderHref(allocator, try encodeDataUri(allocator, mime(bytes) orelse return error.UnsupportedImage, bytes));
}

fn grayscale(allocator: std.mem.Allocator, bytes: []const u8) ![]u8 {
    const href = try encodeDataUri(allocator, mime(bytes) orelse return error.UnsupportedImage, bytes);
    defer allocator.free(href);

    const doc = try loadSvgImage(allocator, href);
    defer doc.deinit();

    var bitmap = try doc.renderToBitmap(.{ .width = 512, .height = 512, .background_color = 0x00000000 });
    defer bitmap.deinit();

    bitmap.convertToRGBA();
    const width: usize = @intCast(bitmap.width());
    const height: usize = @intCast(bitmap.height());
    const stride: usize = @intCast(bitmap.stride());
    const pixels = bitmap.data();
    for (0..height) |y| {
        const row = pixels[y * stride ..][0 .. width * 4];
        for (0..width) |x| {
            const px = row[x * 4 ..][0..3];
            const r: u32 = px[0];
            const g: u32 = px[1];
            const b: u32 = px[2];
            @memset(px, @intCast((r * 77 + g * 150 + b * 29) >> 8));
        }
    }

    return try bitmap.writeToPngAlloc(allocator);
}

fn renderHref(allocator: std.mem.Allocator, href: []const u8) ![]u8 {
    defer allocator.free(href);
    const doc = try loadSvgImage(allocator, href);
    defer doc.deinit();
    var bitmap = try doc.renderToBitmap(.{ .width = 512, .height = 512, .background_color = 0x00000000 });
    defer bitmap.deinit();
    return try bitmap.writeToPngAlloc(allocator);
}

fn loadSvgImage(allocator: std.mem.Allocator, href: []const u8) !lunasvg.Document {
    const svg = try allocator.print(
        \\<svg xmlns="http://www.w3.org/2000/svg" xmlns:xlink="http://www.w3.org/1999/xlink" width="512" height="512">
        \\<image href="{s}" xlink:href="{s}" width="512" height="512" preserveAspectRatio="xMidYMid slice"/>
        \\</svg>
    , .{ href, href });
    defer allocator.free(svg);
    return try lunasvg.Document.loadFromData(svg);
}
