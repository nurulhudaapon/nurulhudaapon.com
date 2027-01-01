// Stores a photo of a stop (JPEG bytes, `?stop=&width=&height=`); answers with the whole timeline.
pub fn PUT(ctx: zx.Route) !void {
    ctx.response.headers.append("Cache-Control", "no-store");
    save(ctx) catch |err| {
        const known = store.message(err);
        if (known == null) std.log.err("travel: photo failed: {any}", .{err});
        ctx.response.setStatus(if (known != null) .bad_request else .bad_gateway);
        return ctx.response.text(known orelse "Couldn't store the photo.");
    };
    var body: std.Io.Writer.Allocating = .init(ctx.arena);
    try zx.util.zxon.serialize(try store.list(ctx.arena), &body.writer, .{});
    ctx.response.text(body.written());
}

fn save(ctx: zx.Route) !void {
    const q = ctx.request.query;
    try store.addPhoto(ctx.arena, try number(i64, q.get("stop")), ctx.request.text() orelse "", try number(u32, q.get("width")), try number(u32, q.get("height")));
}

fn number(comptime T: type, text: ?[]const u8) !T {
    return std.fmt.parseInt(T, text orelse "", 10) catch error.InvalidPhoto;
}

pub const options: zx.Route.Options = .{ .rendering = .request };

const std = @import("std");
const zx = @import("zx");
const store = @import("../../../../travel/store.zig");
