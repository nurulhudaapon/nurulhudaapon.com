// The film's photos: shrinks them for upload and keeps the ones it shows loaded.
const std = @import("std");
const zx = @import("zx");
const Film = @import("../../../../travel.zig").film.Film;

const web = zx.client.web;
const js = zx.client.js;
const Photos = @This();

const max_side = 1920;

const Photo = struct {
    owner: *Photos,
    image: web.HtmlImageElement,
    state: enum { loading, ready, failed } = .loading,
    on_load: js.Callback = undefined,
    on_error: js.Callback = undefined,
};

gpa: std.mem.Allocator,
on_change: *const fn () void,
all: std.AutoHashMapUnmanaged(i64, *Photo) = .empty,

pub fn load(p: *Photos, film: Film) void {
    for (film.nodes) |n| for (n.photos) |photo| p.want(photo.id) catch return;
}

fn want(p: *Photos, id: i64) !void {
    const slot = try p.all.getOrPut(p.gpa, id);
    if (slot.found_existing) return;
    errdefer _ = p.all.remove(id);
    const doc = web.document();
    defer doc.deinit();
    const photo = try p.gpa.create(Photo);
    photo.* = .{ .owner = p, .image = doc.createElement("img", null).as(web.HtmlImageElement) };
    photo.on_load = .bind(photo, loaded, .{});
    photo.on_error = .bind(photo, broken, .{});
    photo.image.addEventListener("load", photo.on_load, null);
    photo.image.addEventListener("error", photo.on_error, null);
    slot.value_ptr.* = photo;
    var buf: [64]u8 = undefined;
    photo.image.setSrc(std.fmt.bufPrint(&buf, "/admin/travel/photos/{d}", .{id}) catch unreachable);
}

fn loaded(photo: *Photo, _: []const js.Value) void {
    photo.state = .ready;
    photo.owner.on_change();
}

fn broken(photo: *Photo, _: []const js.Value) void {
    photo.state = .failed;
    photo.owner.on_change();
}

pub fn get(p: *Photos, id: i64) ?web.HtmlImageElement {
    const photo = p.all.get(id) orelse return null;
    return if (photo.state == .ready) photo.image else null;
}

pub fn waiting(p: *Photos, film: Film) bool {
    for (film.nodes) |n| for (n.photos) |photo| {
        const known = p.all.get(photo.id) orelse continue;
        if (known.state == .loading) return true;
    };
    return false;
}

pub const Small = struct { bytes: []u8, width: u32, height: u32 };

/// A JPEG of `file` without its metadata, such as where it was taken.
pub fn shrink(a: std.mem.Allocator, file: web.File) !Small {
    const bitmap: web.ImageBitmap = .{ .h = try js.awaitValue(web.window().createImageBitmap(file, null).h) };
    defer bitmap.deinit();
    const scale = @min(1, max_side / @as(f64, @floatFromInt(@max(1, @max(bitmap.width(), bitmap.height())))));
    const w: u32 = @intFromFloat(@max(1, @round(@as(f64, @floatFromInt(bitmap.width())) * scale)));
    const h: u32 = @intFromFloat(@max(1, @round(@as(f64, @floatFromInt(bitmap.height())) * scale)));
    const canvas: web.OffscreenCanvas = .new(w, h);
    defer canvas.deinit();
    const ctx: web.OffscreenCanvasRenderingContext2d = .{ .h = canvas.getContext(.@"2d", null) };
    defer ctx.deinit();
    ctx.setFillStyle("#ffffff");
    ctx.fillRect(0, 0, @floatFromInt(w), @floatFromInt(h));
    ctx.setImageSmoothingQuality(.high);
    ctx.drawImage5(bitmap, 0, 0, @floatFromInt(w), @floatFromInt(h));
    const blob: web.Blob = .{ .h = try js.awaitValue(canvas.convertToBlob(.{ .type = @as([]const u8, "image/jpeg"), .quality = 0.86 }).h) };
    defer blob.deinit();
    const buffer = try js.awaitValue(blob.arrayBuffer().h);
    defer buffer.deinit();
    return .{ .bytes = try buffer.bytesAlloc(a), .width = w, .height = h };
}
