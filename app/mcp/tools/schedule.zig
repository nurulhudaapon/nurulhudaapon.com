const std = @import("std");
const tool = @import("../tool.zig");
const settings = @import("../../schedule/settings.zig");
const caldav = @import("../../schedule/caldav.zig");
const calendars = @import("../../schedule/calendars.zig");
const booking = @import("../../schedule/booking.zig");
const slots = @import("../../schedule/slots.zig");

const Context = tool.Context;
const Result = tool.Result;

pub const tools = [_]tool.Def{
    tool.def("list_schedule_availability", .read, "Open booking slots over the schedule horizon (Asia/Dhaka).", listAvailability),
    tool.def("get_schedule_settings", .read, "Booking rules from /admin/availability and the default meeting link.", getSettings),
    tool.def("update_schedule_settings", .write, "Change booking rules. Omitted fields keep their value.", updateSettings),
    tool.def("list_bookings", .read, "Schedule bookings. filter: upcoming|past|cancelled (default upcoming). limit 1-200 (default 50).", listBookings),
    tool.def("get_booking", .read, "One booking by id.", getBooking),
    tool.def("cancel_booking", .destructive, "Cancel a booking: removes it from the calendar and notifies the guest.", cancelBooking),
    tool.def("set_booking_meet_url", .write, "Set the meeting link of one booking; empty resets it to the default.", setMeetUrl),
};

fn listAvailability(c: *Context) Result {
    const rules = settings.load(c.arena);
    const now = c.now();
    const range = slots.horizon(rules, now);
    const busy = if (try caldav.credentials(c.arena)) |creds|
        (try calendars.busy(c.arena, c.io, creds, range, false)).intervals
    else
        &[_]slots.Interval{};
    const days = try slots.availableDays(c.arena, rules, now, busy);

    const Slot = struct { start: i64, end: i64, label: []const u8 };
    const Day = struct { date: []const u8, weekday: []const u8, slots: []const Slot };
    const out = try c.arena.alloc(Day, days.len);
    for (days, out) |day, *d| {
        const day_slots = try c.arena.alloc(Slot, day.slots.len);
        for (day.slots, day_slots) |slot, *s| s.* = .{
            .start = slot.start,
            .end = slot.end,
            .label = try slots.formatTime12(c.arena, slot.start, slots.config.utc_offset_s),
        };
        d.* = .{ .date = day.date, .weekday = day.weekday, .slots = day_slots };
    }
    return tool.ok(c, .{
        .timezone = slots.config.timezone,
        .timezone_label = slots.config.timezone_label,
        .slot_minutes = rules.slot_minutes,
        .days = out,
    });
}

const RulesOut = struct {
    slot_minutes: i64,
    day_start: []const u8,
    day_end: []const u8,
    open_days: []const slots.Weekday,
    horizon_days: i64,
    min_notice_hours: i64,
    meeting_url: []const u8,
    timezone: []const u8 = slots.config.timezone,
};

fn getSettings(c: *Context) Result {
    const rules = settings.load(c.arena);
    var days: std.ArrayList(slots.Weekday) = .empty;
    var it = rules.open_days.iterator();
    while (it.next()) |d| try days.append(c.arena, d);
    return tool.ok(c, RulesOut{
        .slot_minutes = rules.slot_minutes,
        .day_start = settings.formatTime(c.arena, rules.day_start),
        .day_end = settings.formatTime(c.arena, rules.day_end),
        .open_days = days.items,
        .horizon_days = rules.horizon_days,
        .min_notice_hours = rules.min_notice_hours,
        .meeting_url = settings.meetingUrl(c.arena) orelse "",
    });
}

const RulesIn = struct {
    slot_minutes: ?i64 = null,
    day_start: ?[]const u8 = null,
    day_end: ?[]const u8 = null,
    open_days: ?[]const slots.Weekday = null,
    horizon_days: ?i64 = null,
    min_notice_hours: ?i64 = null,
    meeting_url: ?[]const u8 = null,

    pub const docs = .{
        .slot_minutes = "Meeting length, 5-240",
        .day_start = "First slot, HH:MM local time",
        .day_end = "Last slot ends by, HH:MM local time",
        .horizon_days = "How far ahead guests can book, 1-90",
        .min_notice_hours = "Earliest booking from now, 0-336",
        .meeting_url = "Default meeting link (http/https); empty clears it",
    };
};

fn updateSettings(c: *Context, args: RulesIn) Result {
    var rules = settings.load(c.arena);
    if (args.slot_minutes) |v| rules.slot_minutes = v;
    if (args.day_start) |v| rules.day_start = settings.parseTime(v) orelse return tool.fail(c, "day_start must be HH:MM");
    if (args.day_end) |v| rules.day_end = settings.parseTime(v) orelse return tool.fail(c, "day_end must be HH:MM");
    if (args.horizon_days) |v| rules.horizon_days = v;
    if (args.min_notice_hours) |v| rules.min_notice_hours = v;
    if (args.open_days) |days| {
        rules.open_days = .empty;
        for (days) |d| rules.open_days.insert(d);
    }
    const url = args.meeting_url orelse settings.meetingUrl(c.arena) orelse "";
    settings.update(c.arena, rules, url) catch |err| return switch (err) {
        error.InvalidRules => tool.fail(c, "Those rules don't fit: check the ranges, that slots fit in the day, and at least one open day."),
        error.InvalidUrl => tool.fail(c, "meeting_url must start with http:// or https://"),
        else => err,
    };
    return getSettings(c);
}

const ListBookings = struct {
    filter: booking.Filter = .upcoming,
    limit: i64 = 50,
};

fn listBookings(c: *Context, args: ListBookings) Result {
    const limit = std.math.clamp(args.limit, 1, 200);
    const rows = try booking.list(c.arena, args.filter, limit, c.now());
    return tool.ok(c, .{ .filter = @tagName(args.filter), .limit = limit, .bookings = rows });
}

const Id = struct {
    id: []const u8,

    pub const docs = .{ .id = "Booking id" };
};

fn getBooking(c: *Context, args: Id) Result {
    const row = try booking.get(c.arena, c.io, args.id) orelse return tool.fail(c, "Booking not found");
    return tool.ok(c, row);
}

fn cancelBooking(c: *Context, args: Id) Result {
    booking.cancel(c.arena, c.io, args.id) catch |err| return switch (err) {
        error.NotConfigured => tool.fail(c, "Add the CalDAV credentials in settings first."),
        else => err,
    };
    _ = calendars.requestSync(c.arena, c.io, c.route.response, true);
    return tool.ok(c, .{ .id = args.id, .cancelled = true });
}

fn setMeetUrl(c: *Context, args: struct { id: []const u8, url: []const u8 }) Result {
    const url = std.mem.trim(u8, args.url, " \t\r\n");
    booking.setMeetUrl(args.id, url) catch |err| return switch (err) {
        error.InvalidUrl => tool.fail(c, "url must start with http:// or https://"),
        error.NotFound => tool.fail(c, "No active booking with that id."),
        else => err,
    };
    return tool.ok(c, .{ .id = args.id, .meet_url = url });
}
