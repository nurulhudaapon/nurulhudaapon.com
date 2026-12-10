const std = @import("std");
const zx = @import("zx");
const github = @import("../github.zig");
const settings = @import("../schedule/settings.zig");

// Secrets from `zx.secrets` (`.env` locally, Worker secrets in prod) win over the db.
const secrets = std.StaticStringMap([]const u8).initComptime(.{
    .{ "caldav_username", "CALDAV_USER" },
    .{ "caldav_password", "CALDAV_PASS" },
    .{ "ibkr_flex_token", "IBKR_FLEX_TOKEN" },
    .{ "github_token", "GITHUB_TOKEN" },
    .{ "mcp_token", "MCP_TOKEN" },
    .{ "oauth_github_client_id", "OAUTH_GITHUB_CLIENT_ID" },
    .{ "oauth_github_client_secret", "OAUTH_GITHUB_CLIENT_SECRET" },
});

pub fn fromSecret(arena: std.mem.Allocator, cat: []const u8) ?[]const u8 {
    const name = secrets.get(cat) orelse return null;
    const val = zx.secrets.get(arena, name) catch return null;
    return if (val) |v| if (v.len > 0) v else null else null;
}

pub fn get(arena: std.mem.Allocator, cat: []const u8) ?[]const u8 {
    if (fromSecret(arena, cat)) |v| return v;
    const row = zx.db.row(arena, struct { val: []const u8 },
        \\SELECT val FROM credentials WHERE cat = ?1 LIMIT 1
    , .{cat}) catch return null;
    return if (row) |r| r.val else null;
}

pub fn put(batch: *zx.Db.Batch, cat: []const u8, val: []const u8) !void {
    try remove(batch, cat);
    if (val.len > 0) _ = try batch.run("INSERT INTO credentials (cat, val) VALUES (?1, ?2)", .{ cat, val });
}

pub fn putUnlessEmpty(batch: *zx.Db.Batch, cat: []const u8, val: []const u8) !void {
    const trimmed = std.mem.trim(u8, val, " \t\r\n");
    if (trimmed.len == 0) return;
    try put(batch, cat, trimmed);
}

pub fn remove(batch: *zx.Db.Batch, cat: []const u8) !void {
    _ = try batch.run("DELETE FROM credentials WHERE cat = ?1", .{cat});
}

pub fn has(arena: std.mem.Allocator, cat: []const u8) bool {
    return get(arena, cat) != null;
}

pub fn apply(arena: std.mem.Allocator) void {
    if (get(arena, "github_token")) |token| {
        github.setToken(token) catch |err| std.log.warn("credentials: github token: {any}", .{err});
    }
}

pub const Secret = union(enum) { keep, set: []const u8, clear };

/// What /admin/settings changes; null and `.keep` leave a value as it is.
pub const Update = struct {
    ibkr_flex_token: Secret = .keep,
    ibkr_flex_query_id: ?[]const u8 = null,
    caldav_username: ?[]const u8 = null,
    caldav_password: Secret = .keep,
    caldav_calendar_url: ?[]const u8 = null,
    caldav_organizer_email: ?[]const u8 = null,
    caldav_meeting_url: ?[]const u8 = null,
    github_token: Secret = .keep,
    mcp_token: Secret = .keep,
    mcp_token_ttl_days: ?u32 = null,
};

/// Returns whether a secret was cleared.
pub fn update(arena: std.mem.Allocator, u: Update) !bool {
    if (u.caldav_meeting_url) |url| if (url.len > 0 and !settings.isHttpUrl(std.mem.trim(u8, url, " \t\r\n"))) return error.InvalidUrl;
    if (u.mcp_token_ttl_days) |days| if (days < 1 or days > mcp_token_ttl_days_max) return error.InvalidTtl;

    var batch: zx.Db.Batch = .init(arena);
    var cleared = false;
    const info = @typeInfo(Update).@"struct";
    inline for (info.field_names, info.field_types) |cat, T| {
        const value = @field(u, cat);
        switch (T) {
            Secret => switch (value) {
                .keep => {},
                .set => |secret| try putUnlessEmpty(&batch, cat, secret),
                .clear => {
                    try remove(&batch, cat);
                    cleared = true;
                },
            },
            ?[]const u8 => if (value) |v| try put(&batch, cat, std.mem.trim(u8, v, " \t\r\n")),
            ?u32 => if (value) |n| try put(&batch, cat, try arena.print("{d}", .{n})),
            else => @compileError("credentials.Update: unhandled field " ++ cat),
        }
    }
    try batch.exec(zx.db);
    apply(arena);
    return cleared;
}

pub const Ibkr = struct {
    token: []const u8,
    query_id: []const u8,

    pub fn load(arena: std.mem.Allocator) ?Ibkr {
        const token = get(arena, "ibkr_flex_token") orelse return null;
        const query_id = get(arena, "ibkr_flex_query_id") orelse return null;
        if (token.len == 0 or query_id.len == 0) return null;
        return .{ .token = token, .query_id = query_id };
    }
};

pub const CaldavForm = struct {
    username: []const u8 = "",
    password_set: bool = false,
    calendar_url: []const u8 = "",
    organizer_email: []const u8 = "",
    meeting_url: []const u8 = "",

    pub fn load(arena: std.mem.Allocator) CaldavForm {
        return .{
            .username = get(arena, "caldav_username") orelse "",
            .password_set = has(arena, "caldav_password"),
            .calendar_url = get(arena, "caldav_calendar_url") orelse "",
            .organizer_email = get(arena, "caldav_organizer_email") orelse "",
            .meeting_url = get(arena, "caldav_meeting_url") orelse "",
        };
    }
};

pub const IbkrForm = struct {
    token_set: bool = false,
    query_id: []const u8 = "",

    pub fn load(arena: std.mem.Allocator) IbkrForm {
        return .{
            .token_set = has(arena, "ibkr_flex_token"),
            .query_id = get(arena, "ibkr_flex_query_id") orelse "",
        };
    }
};

pub fn githubTokenSet(arena: std.mem.Allocator) bool {
    return has(arena, "github_token");
}

pub fn mcpTokenSet(arena: std.mem.Allocator) bool {
    return has(arena, "mcp_token");
}

pub const mcp_token_ttl_days_default: u32 = 1;
pub const mcp_token_ttl_days_max: u32 = 365;

pub fn mcpTokenTtlDays(arena: std.mem.Allocator) u32 {
    const raw = get(arena, "mcp_token_ttl_days") orelse return mcp_token_ttl_days_default;
    const n = std.fmt.parseInt(u32, std.mem.trim(u8, raw, " \t\r\n"), 10) catch return mcp_token_ttl_days_default;
    if (n == 0) return mcp_token_ttl_days_default;
    return @min(n, mcp_token_ttl_days_max);
}
