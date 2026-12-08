const std = @import("std");
const tool = @import("../tool.zig");
const github = @import("../../github.zig");
const ask = @import("../../ask.zig");
const booking = @import("../../schedule.zig").booking;
const store = @import("../../blog.zig").store;

const Context = tool.Context;
const Result = tool.Result;

pub const tools = [_]tool.Def{
    tool.def("site_info", .read, "Public site metadata.", siteInfo),
    tool.def("admin_overview", .read, "The /admin home: unanswered questions, upcoming bookings, unsynced posts.", overview),
    tool.def("list_github_repos", .read, "Pinned GitHub repositories with stars and forks.", listRepos),
};

fn siteInfo(c: *Context) Result {
    return tool.ok(c, .{
        .name = "nurulhudaapon.com",
        .url = "https://nurulhudaapon.com",
        .mcp = "/mcp",
        .blog = "/blog",
        .schedule = "/schedule",
    });
}

fn overview(c: *Context) Result {
    booking.syncUpcoming(c.arena, c.io);
    const now = c.now();
    return tool.ok(c, .{
        .questions = ask.counts(c.arena),
        .unanswered = try ask.list(c.arena, .unanswered),
        .bookings = booking.counts(c.arena, now),
        .upcoming = try booking.list(c.arena, .upcoming, 5, now),
        .unsynced_posts = (try store.pending(c.arena)).len,
    });
}

fn listRepos(c: *Context) Result {
    const repos = github.Client.init(c.arena, c.io).pinned() catch |err|
        return tool.fail(c, try c.arena.print("GitHub unavailable: {s}", .{@errorName(err)}));
    return tool.ok(c, .{ .repos = repos });
}
