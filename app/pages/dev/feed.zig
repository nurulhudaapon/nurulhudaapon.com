const std = @import("std");
const zx = @import("zx");
const github = @import("../../github.zig");

pub const Counts = struct {
    stars: u32 = 0,
    forks: u32 = 0,
};

const Watcher = struct { repo: []const u8, counts: *zx.State(Counts) };

var watchers: [32]Watcher = undefined;
var len: usize = 0;
var requested = false;

pub fn watch(io: std.Io, repo: []const u8, counts: *zx.State(Counts)) void {
    for (watchers[0..len]) |w| if (w.counts == counts) return;
    if (len == watchers.len) return;
    watchers[len] = .{ .repo = zx.allocator.dupe(u8, repo) catch return, .counts = counts };
    len += 1;

    if (requested) return;
    requested = true;
    var client: zx.http.Client = .{ .io = io, .allocator = zx.allocator };
    defer client.deinit();
    client.fetchThen(.{ .url = github.endpoint }, {}, onLoad);
}

fn onLoad(_: void, result: zx.http.Client.Error!zx.http.Client.Result) void {
    const res = result catch {
        requested = false;
        return;
    };
    if (res.status.class() != .success) return;

    const payload = zx.util.zxon.parse(struct { repos: []const github.Stats }, zx.allocator, res.body, .{}) catch return;

    for (watchers[0..len]) |w| {
        if (countsFor(payload.repos, w.repo)) |c| w.counts.set(c);
    }
}

fn countsFor(repos: []const github.Stats, repo: []const u8) ?Counts {
    if (repos.len == 0) return null;
    if (repo.len > 0) {
        for (repos) |r| {
            if (std.mem.eql(u8, r.repo, repo)) return .{ .stars = r.stars, .forks = r.forks };
        }
        return null;
    }
    var total: Counts = .{};
    for (repos) |r| {
        total.stars += r.stars;
        total.forks += r.forks;
    }
    return total;
}
