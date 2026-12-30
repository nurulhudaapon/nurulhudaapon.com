pub fn GET(ctx: zx.Route) !void {
    const id = std.fmt.parseInt(i64, ctx.request.params.get("id") orelse "", 10) catch 0;
    const bytes = try store.photo(ctx.arena, id) orelse {
        ctx.response.setStatus(.not_found);
        return ctx.response.text("Not found");
    };
    ctx.response.text(bytes);
    ctx.response.headers.set("Content-Type", "image/jpeg");
    ctx.response.headers.set("Cache-Control", "private, max-age=31536000, immutable");
}

pub const options: zx.Route.Options = .{ .rendering = .request };

const std = @import("std");
const zx = @import("zx");
const store = @import("../../../../../travel.zig").store;
