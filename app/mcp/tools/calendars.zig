const std = @import("std");
const tool = @import("../tool.zig");
const site = @import("../../site.zig");
const caldav = @import("../../schedule/caldav.zig");
const calendars = @import("../../schedule/calendars.zig");
const ical = @import("../../schedule/ical.zig");
const week = @import("../../schedule/week.zig");
const slots = @import("../../schedule/slots.zig");

const Context = tool.Context;
const Result = tool.Result;

pub const tools = [_]tool.Def{
    tool.def("list_calendars", .read, "Calendars on /admin/calendar, their settings, and the subscription links.", list),
    tool.def("calendar_week", .read, "Events of the visible calendars for one week (from the synced copies).", weekEvents),
    tool.def("sync_icloud_calendars", .write, "List the iCloud account's calendars again and refetch every calendar's events.", syncIcloud),
    tool.def("add_calendar_feed", .write, "Add an iCal (.ics / webcal) calendar by link.", addFeed),
    tool.def("update_calendar", .write, "Rename, recolor, show/hide a calendar, or choose whether it blocks booking or joins the feed. " ++
        "Omitted fields keep their value.", update),
    tool.def("remove_calendar_feed", .destructive, "Remove an iCal calendar (iCloud calendars can only be hidden).", removeFeed),
    tool.def("set_calendar_prefs", .write, "Calendar preferences: refresh interval and the first day of the week.", setPrefs),
    tool.def("create_calendar_link", .write, "Create a subscription link for the combined feed. Its URL is only shown now.", createLink),
    tool.def("revoke_calendar_link", .destructive, "Revoke a subscription link; anything subscribed stops updating.", revokeLink),
};

const SourceOut = struct {
    id: i64,
    kind: calendars.Kind,
    name: []const u8,
    host: []const u8,
    color: []const u8,
    visible: bool,
    blocks_booking: bool,
    in_feed: bool,
    synced_at: ?[]const u8,
};

fn list(c: *Context) Result {
    const sources = try calendars.list(c.arena);
    const out = try c.arena.alloc(SourceOut, sources.len);
    for (sources, out) |s, *o| o.* = .{
        .id = s.id,
        .kind = s.kind,
        .name = s.name,
        .host = s.host(),
        .color = s.color,
        .visible = s.visible,
        .blocks_booking = s.blocks_booking,
        .in_feed = s.in_feed,
        .synced_at = s.synced_at,
    };
    return tool.ok(c, .{
        .calendars = out,
        .prefs = calendars.Prefs.load(c.arena),
        .links = try calendars.Link.list(c.arena),
        .icloud_ready = (caldav.credentials(c.arena) catch null) != null,
    });
}

const WeekOut = struct {
    calendar_id: i64,
    calendar: []const u8,
    stale: bool,
    events: []const ical.Event,
};

fn weekEvents(c: *Context, args: struct {
    date: []const u8 = "",

    pub const docs = .{ .date = "Any day in the week, YYYY-MM-DD; default this week" };
}) Result {
    const now = c.now();
    const anchor = if (args.date.len == 0) now else week.parseDate(args.date) orelse return tool.fail(c, "date must be YYYY-MM-DD");
    const start = week.start(anchor, calendars.Prefs.load(c.arena).week_start);
    const range: slots.Interval = .{ .start = start, .end = start + std.time.s_per_week };

    const loaded = try calendars.visible(c.arena, range, now);
    const out = try c.arena.alloc(WeekOut, loaded.len);
    var stale = false;
    for (loaded, out) |l, *o| {
        stale = stale or l.stale;
        o.* = .{ .calendar_id = l.source.id, .calendar = l.source.name, .stale = l.stale, .events = l.events };
    }
    if (stale) _ = calendars.requestSync(c.arena, c.io, c.route.response, false);

    var buf: [10]u8 = undefined;
    return tool.ok(c, .{
        .week_start = week.formatDate(&buf, start),
        .start = range.start,
        .end = range.end,
        .timezone = slots.config.timezone,
        .refreshing = stale,
        .calendars = out,
    });
}

fn syncIcloud(c: *Context) Result {
    calendars.syncIcloud(c.arena, c.io) catch |err| return failed(c, err);
    _ = calendars.requestSync(c.arena, c.io, c.route.response, true);
    return list(c);
}

fn addFeed(c: *Context, args: struct {
    url: []const u8,
    name: []const u8 = "",
    color: []const u8 = "",

    pub const docs = .{ .url = "https://, http:// or webcal:// link to an .ics file", .color = "Hex color, e.g. #2563eb" };
}) Result {
    calendars.addFeed(c.arena, c.io, args.url, args.name, args.color) catch |err| return failed(c, err);
    _ = calendars.requestSync(c.arena, c.io, c.route.response, true);
    return list(c);
}

fn update(c: *Context, args: struct {
    id: i64,
    name: ?[]const u8 = null,
    color: ?[]const u8 = null,
    visible: ?bool = null,
    blocks_booking: ?bool = null,
    in_feed: ?bool = null,

    pub const docs = .{
        .blocks_booking = "Its events count as busy time on /schedule",
        .in_feed = "Its events appear in the subscription feed",
    };
}) Result {
    const s = for (try calendars.list(c.arena)) |s| {
        if (s.id == args.id) break s;
    } else return tool.fail(c, "Calendar not found");
    calendars.update(args.id, .{
        .name = args.name orelse s.name,
        .color = args.color orelse s.color,
        .visible = args.visible orelse s.visible,
        .blocks_booking = args.blocks_booking orelse s.blocks_booking,
        .in_feed = args.in_feed orelse s.in_feed,
    }) catch |err| return failed(c, err);
    return list(c);
}

const Id = struct { id: i64 };

fn removeFeed(c: *Context, args: Id) Result {
    try calendars.removeFeed(args.id);
    return list(c);
}

fn setPrefs(c: *Context, args: struct {
    stale_minutes: ?i64 = null,
    week_start: ?slots.Weekday = null,

    pub const docs = .{ .stale_minutes = "Refetch events older than this, 1-1440" };
}) Result {
    var prefs: calendars.Prefs = .load(c.arena);
    if (args.stale_minutes) |m| prefs.stale_minutes = m;
    if (args.week_start) |d| prefs.week_start = d;
    prefs.save(c.arena) catch |err| return failed(c, err);
    return tool.ok(c, prefs);
}

fn createLink(c: *Context, args: struct {
    label: []const u8,
    detail: calendars.Detail = .busy,

    pub const docs = .{ .label = "What it's for, e.g. the device; up to 60 characters" };
}) Result {
    const token = calendars.Link.create(c.arena, c.io, args.label, args.detail) catch |err| return failed(c, err);
    const url = try calendars.Link.url(c.arena, site.origin(c.route.request), token);
    return tool.ok(c, .{ .url = url.https, .webcal = url.webcal, .detail = args.detail.label() });
}

fn revokeLink(c: *Context, args: Id) Result {
    try calendars.Link.revoke(args.id);
    return tool.ok(c, .{ .id = args.id, .revoked = true });
}

fn failed(c: *Context, err: anyerror) Result {
    return tool.fail(c, calendars.message(err) orelse return err);
}
