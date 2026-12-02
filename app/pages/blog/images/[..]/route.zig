pub fn GET(ctx: zx.RouteContext) !void {
    const path = ctx.request.pathname;
    if (!std.mem.startsWith(u8, path, prefix)) return error.InvalidPath;

    const img = store.image(ctx.arena, ctx.io, path[prefix.len..]) catch |err| switch (err) {
        error.NotFound, error.InvalidPath => {
            ctx.response.setStatus(.not_found);
            return ctx.response.text("Not found");
        },
        else => return err,
    };
    ctx.response.text(img.bytes);
    ctx.response.headers.set("Content-Type", img.mime);
    ctx.response.headers.set("Cache-Control", "public, max-age=31536000, immutable");
}

const prefix = "/blog/images/";

pub const options = zx.RouteOptions{ .rendering = .request };

const zx = @import("zx");
const std = @import("std");
const store = @import("../../../../blog.zig").store;
