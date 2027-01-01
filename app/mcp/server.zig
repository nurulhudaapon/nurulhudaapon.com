const std = @import("std");
const zx = @import("zx");
const store = @import("store.zig");
const tool = @import("tool.zig");

const toolsets = .{
    @import("tools/site.zig"),
    @import("tools/blog.zig"),
    @import("tools/schedule.zig"),
    @import("tools/calendars.zig"),
    @import("tools/questions.zig"),
    @import("tools/finance.zig"),
    @import("tools/travel.zig"),
    @import("tools/settings.zig"),
};

pub fn serve(ctx: zx.Route) !void {
    var context: tool.Context = .{ .arena = ctx.arena, .io = ctx.io, .route = ctx };
    var server = try create(ctx.arena);
    defer server.deinit();
    return store.endpoint(ctx).handle(ctx, &server, &context);
}

fn create(allocator: std.mem.Allocator) !tool.Server {
    var server: tool.Server = .init(allocator, .{
        .name = "nurulhudaapon.com",
        .version = "4.0.0",
        .title = "nurulhudaapon.com MCP",
        .instructions = "Everything the /admin panel does: blog posts (drafts, publish, git sync, images), " ++
            "bookings and availability, calendars, /ask questions, finance (accounts, balances, allocations, FX, zakat), " ++
            "the travel timeline and settings. Times are unix seconds; the schedule runs in Asia/Dhaka.",
    });
    inline for (toolsets) |set| {
        for (set.tools) |t| try server.addTool(t.tool, t.handler);
    }
    return server;
}
