// Provider credentials are the `oauth_<id>_client_id` and `oauth_<id>_client_secret`
// rows in `credentials`; only account ids listed in `oauth_<id>_allowed`
// (comma-separated) may sign in.

const home = "/admin";

pub fn of(ctx: anytype) !Auth {
    return .init(ctx, .{ .vtable = &vtable }, .{
        .origin = site.origin(ctx.request),
        .site_name = "nurulhudaapon.com",
        .home = home,
        .account_path = "/admin/settings",
        .providers = &.{Auth.Oauth.providers.github},
    });
}

// For templates, which can't fail: the endpoint URL, or its default path.
pub fn url(ctx: anytype, comptime endpoint: Auth.Endpoint) []const u8 {
    const fallback = "/auth/" ++ @tagName(endpoint);
    const auth = of(ctx) catch return fallback;
    return auth.url(ctx.arena, endpoint) catch fallback;
}

const vtable = kit.auth.store.vtable(.{
    .config = config,
    .authorize = authorize,
    .putSession = store.putSession,
    .getSession = store.getSession,
    .deleteSession = store.deleteSession,
    .passkeys = store.passkeys,
});

fn config(_: ?*anyopaque, arena: std.mem.Allocator, provider: []const u8) ?Auth.Oauth.Config {
    const id = arena.print("oauth_{s}_client_id", .{provider}) catch return null;
    const secret = arena.print("oauth_{s}_client_secret", .{provider}) catch return null;
    return .{
        .client_id = credentials.get(arena, id) orelse return null,
        .client_secret = credentials.get(arena, secret) orelse return null,
    };
}

fn authorize(_: ?*anyopaque, arena: std.mem.Allocator, owner: Auth.Account) anyerror!bool {
    const allowed = credentials.get(arena, try arena.print("oauth_{s}_allowed", .{owner.provider})) orelse return false;
    var ids = std.mem.tokenizeAny(u8, allowed, ", \t\r\n");
    while (ids.next()) |id| if (std.mem.eql(u8, id, owner.id)) return true;
    return false;
}

const std = @import("std");
const zx = @import("zx");
const kit = @import("kit");
const Auth = zx.Auth;
const credentials = @import("../db/credentials.zig");
const site = @import("../site.zig");
const store = @import("store.zig");
