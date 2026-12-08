const tool = @import("../tool.zig");
const credentials = @import("../../db/credentials.zig");

const Context = tool.Context;
const Result = tool.Result;

pub const tools = [_]tool.Def{
    tool.def("get_settings", .read, "Integration settings from /admin/settings. Secrets are never returned, only whether each is set.", get),
    tool.def("update_settings", .write, "Change integration settings. Omitted fields keep their value; list secrets to remove in clear. " ++
        "The MCP secret itself can only be changed in /admin/settings.", update),
};

fn get(c: *Context) Result {
    const caldav: credentials.CaldavForm = .load(c.arena);
    const ibkr: credentials.IbkrForm = .load(c.arena);
    return tool.ok(c, .{
        .ibkr_flex_token_set = ibkr.token_set,
        .ibkr_flex_query_id = ibkr.query_id,
        .caldav_username = caldav.username,
        .caldav_password_set = caldav.password_set,
        .caldav_calendar_url = caldav.calendar_url,
        .caldav_organizer_email = caldav.organizer_email,
        .caldav_meeting_url = caldav.meeting_url,
        .github_token_set = credentials.githubTokenSet(c.arena),
        .mcp_token_ttl_days = credentials.mcpTokenTtlDays(c.arena),
    });
}

const SecretName = enum { ibkr_flex_token, caldav_password, github_token };

const Args = struct {
    ibkr_flex_token: ?[]const u8 = null,
    ibkr_flex_query_id: ?[]const u8 = null,
    caldav_username: ?[]const u8 = null,
    caldav_password: ?[]const u8 = null,
    caldav_calendar_url: ?[]const u8 = null,
    caldav_organizer_email: ?[]const u8 = null,
    caldav_meeting_url: ?[]const u8 = null,
    github_token: ?[]const u8 = null,
    mcp_token_ttl_days: ?u32 = null,
    clear: []const SecretName = &.{},

    pub const docs = .{
        .caldav_password = "iCloud app-specific password",
        .caldav_meeting_url = "Default meeting link for bookings; empty clears it",
        .mcp_token_ttl_days = "How long MCP sign-ins last, 1-365",
        .clear = "Secrets to remove",
    };
};

fn update(c: *Context, args: Args) Result {
    var u: credentials.Update = .{
        .ibkr_flex_query_id = args.ibkr_flex_query_id,
        .caldav_username = args.caldav_username,
        .caldav_calendar_url = args.caldav_calendar_url,
        .caldav_organizer_email = args.caldav_organizer_email,
        .caldav_meeting_url = args.caldav_meeting_url,
        .mcp_token_ttl_days = args.mcp_token_ttl_days,
    };
    inline for (@typeInfo(SecretName).@"enum".field_names) |name| {
        if (@field(args, name)) |v| @field(u, name) = .{ .set = v };
    }
    for (args.clear) |name| switch (name) {
        inline else => |n| @field(u, @tagName(n)) = .clear,
    };
    _ = credentials.update(c.arena, u) catch |err| return switch (err) {
        error.InvalidUrl => tool.fail(c, "caldav_meeting_url must start with http:// or https://"),
        error.InvalidTtl => tool.fail(c, "mcp_token_ttl_days must be 1-365"),
        else => err,
    };
    return get(c);
}
