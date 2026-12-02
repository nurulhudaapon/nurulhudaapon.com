// Stores an image the post editor uploads (raw bytes, `?name=`, `X-Image-*` headers); answers with its `src`.
pub fn PUT(ctx: zx.RouteContext) !void {
    const slug = ctx.request.params.get("slug") orelse return error.MissingParameter;
    const bytes = ctx.request.text() orelse "";
    if (bytes.len == 0 or bytes.len > max_bytes or !std.mem.eql(u8, slug, try posts.slugify(ctx.arena, slug))) {
        ctx.response.setStatus(.bad_request);
        return ctx.response.text("Expected an image of at most 10 MB.");
    }
    const src = store.stageImage(ctx.arena, slug, ctx.request.query.get("name") orelse "image", bytes, info(ctx)) catch |err| {
        zx.log.err("posts: image upload for {s} failed: {any}", .{ slug, err });
        ctx.response.setStatus(.bad_gateway);
        return ctx.response.text("Couldn't store the image.");
    };
    ctx.response.text(src);
}

// `?src=images/…`: "1" when the image's size is recorded, "0" when not.
pub fn GET(ctx: zx.RouteContext) !void {
    const src = ctx.request.query.get("src") orelse "";
    if (!std.mem.startsWith(u8, src, "images/")) return ctx.response.setStatus(.bad_request);
    const known = store.imageInfo(ctx.arena, src) catch null;
    ctx.response.text(if (known != null) "1" else "0");
}

// `?src=images/…` with `X-Image-*` headers: records the size and placeholder of a stored image.
pub fn POST(ctx: zx.RouteContext) !void {
    const src = ctx.request.query.get("src") orelse "";
    const i = info(ctx) orelse return ctx.response.setStatus(.bad_request);
    if (!std.mem.startsWith(u8, src, "images/")) return ctx.response.setStatus(.bad_request);
    store.setImageInfo(ctx.arena, src, i) catch |err| {
        zx.log.warn("posts: recording {s} failed: {any}", .{ src, err });
        return ctx.response.setStatus(if (err == error.NotFound) .not_found else .bad_gateway);
    };
    ctx.response.setStatus(.no_content);
}

fn info(ctx: zx.RouteContext) ?store.Info {
    const h = ctx.request.headers;
    return .parse(h.get("x-image-width") orelse return null, h.get("x-image-height") orelse return null, h.get("x-image-placeholder") orelse "");
}

const max_bytes = 10 * 1024 * 1024;

pub const options = zx.RouteOptions{ .rendering = .request };

const std = @import("std");
const zx = @import("zx");
const posts = @import("../../../../../blog.zig").posts;
const store = @import("../../../../../blog.zig").store;
