const std = @import("std");
const zx = @import("zx");
const store = @import("store.zig");
const tool = @import("tool.zig");

const tools = @import("tools/site.zig").tools ++
    @import("tools/blog.zig").tools ++
    @import("tools/schedule.zig").tools ++
    @import("tools/calendars.zig").tools ++
    @import("tools/questions.zig").tools ++
    @import("tools/finance.zig").tools ++
    @import("tools/travel.zig").tools ++
    @import("tools/settings.zig").tools;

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
    for (tools) |t| try server.addTool(t.tool, t.handler);
    return server;
}
