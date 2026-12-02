// Stores an image the post editor uploads (raw bytes, `?name=`); answers with its `src`.
pub fn PUT(ctx: zx.RouteContext) !void {
    const slug = ctx.request.params.get("slug") orelse return error.MissingParameter;
    const bytes = ctx.request.text() orelse "";
    if (bytes.len == 0 or bytes.len > max_bytes or !std.mem.eql(u8, slug, try posts.slugify(ctx.arena, slug))) {
        ctx.response.setStatus(.bad_request);
        return ctx.response.text("Expected an image of at most 10 MB.");
    }
    const src = store.stageImage(ctx.arena, slug, ctx.request.query.get("name") orelse "image", bytes) catch |err| {
        zx.log.err("posts: image upload for {s} failed: {any}", .{ slug, err });
        ctx.response.setStatus(.bad_gateway);
        return ctx.response.text("Couldn't store the image.");
    };
    ctx.response.text(src);
}

const max_bytes = 10 * 1024 * 1024;

pub const options = zx.RouteOptions{ .rendering = .request };

const std = @import("std");
const zx = @import("zx");
const posts = @import("../../../../../blog.zig").posts;
const store = @import("../../../../../blog.zig").store;
