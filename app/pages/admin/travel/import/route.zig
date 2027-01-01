// Stores the stops the browser found in a Google Timeline export; answers with the whole timeline.
pub fn PUT(ctx: zx.Route) !void {
    ctx.response.headers.append("Cache-Control", "no-store");
    store.import(ctx.request.text() orelse "") catch |err| {
        std.log.err("travel: import failed: {any}", .{err});
        ctx.response.setStatus(.bad_request);
        return ctx.response.text(store.message(err) orelse "Couldn't save the timeline.");
    };
    var body: std.Io.Writer.Allocating = .init(ctx.arena);
    try zx.util.zxon.serialize(try store.list(ctx.arena), &body.writer, .{});
    ctx.response.text(body.written());
}

pub const options: zx.Route.Options = .{ .rendering = .request };

const std = @import("std");
const zx = @import("zx");
const store = @import("../../../../travel/store.zig");
