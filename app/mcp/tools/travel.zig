const tool = @import("../tool.zig");
const day = @import("../../travel/day.zig");
const Stop = @import("../../travel/Stop.zig");
const store = @import("../../travel/store.zig");

const Context = tool.Context;
const Result = tool.Result;

pub const tools = [_]tool.Def{
    tool.def("list_travel", .read, "Travel timeline behind the /admin/travel map film: places, dates and how each was reached.", list),
    tool.def("add_travel_stop", .write, "Add a place to the travel timeline.", add),
    tool.def("update_travel_stop", .write, "Change a stop's place, position, dates or transport, or hide it from the film. Omitted fields keep their value.", update),
    tool.def("delete_travel_stop", .destructive, "Delete a stop. Later imports won't bring it back.", delete),
};

const StopOut = struct {
    id: i64,
    source: Stop.Source,
    place: []const u8,
    country: []const u8,
    lat: f64,
    lng: f64,
    arrived: []const u8,
    left: []const u8,
    mode: Stop.Mode,
    home: bool,
    hidden: bool,
};

fn list(c: *Context, args: struct {
    year: ?i64 = null,

    pub const docs = .{ .year = "Only stops during this year" };
}) Result {
    const stops = try store.list(c.arena);
    const out = try c.arena.alloc(StopOut, stops.len);
    var n: usize = 0;
    for (stops) |s| {
        if (args.year) |y| if (day.of(s.arrived).year > y or day.of(s.left).year < y) continue;
        out[n] = .{
            .id = s.id,
            .source = s.source,
            .place = s.place,
            .country = s.country,
            .lat = s.lat,
            .lng = s.lng,
            .arrived = day.iso(c.arena, s.arrived),
            .left = day.iso(c.arena, s.left),
            .mode = s.mode,
            .home = s.home,
            .hidden = s.hidden,
        };
        n += 1;
    }
    return tool.ok(c, .{ .stops = out[0..n] });
}

fn add(c: *Context, args: struct {
    place: []const u8,
    country: []const u8 = "",
    lat: f64,
    lng: f64,
    arrived: []const u8,
    left: []const u8 = "",
    mode: Stop.Mode = .auto,

    pub const docs = .{
        .country = "Name or two-letter code",
        .arrived = "YYYY-MM-DD",
        .left = "YYYY-MM-DD; default the arrival day",
        .mode = "How it was reached; auto picks by distance",
    };
}) Result {
    store.add(c.arena, .{
        .place = args.place,
        .country = args.country,
        .lat = args.lat,
        .lng = args.lng,
        .arrived = args.arrived,
        .left = args.left,
        .mode = args.mode,
    }) catch |err| return failed(c, err);
    return tool.ok(c, .{ .place = args.place, .added = true });
}

fn update(c: *Context, args: struct {
    id: i64,
    place: ?[]const u8 = null,
    country: ?[]const u8 = null,
    lat: ?f64 = null,
    lng: ?f64 = null,
    arrived: ?[]const u8 = null,
    left: ?[]const u8 = null,
    mode: ?Stop.Mode = null,
    hidden: ?bool = null,

    pub const docs = .{ .country = "Name or two-letter code", .arrived = "YYYY-MM-DD", .left = "YYYY-MM-DD" };
}) Result {
    change(c, args) catch |err| return failed(c, err);
    return tool.ok(c, .{ .id = args.id, .updated = true });
}

fn change(c: *Context, args: anytype) !void {
    if (args.country != null or args.lat != null or args.lng != null or args.arrived != null or args.left != null) {
        const s = for (try store.list(c.arena)) |s| {
            if (s.id == args.id) break s;
        } else return error.NotFound;
        try store.edit(c.arena, args.id, .{
            .place = args.place orelse s.place,
            .country = args.country orelse s.country,
            .lat = args.lat orelse s.lat,
            .lng = args.lng orelse s.lng,
            .arrived = args.arrived orelse day.iso(c.arena, s.arrived),
            .left = args.left orelse day.iso(c.arena, s.left),
            .mode = args.mode orelse s.mode,
        });
    }
    try store.update(args.id, .{ .place = args.place, .mode = args.mode, .hidden = args.hidden });
}

fn delete(c: *Context, args: struct { id: i64 }) Result {
    try store.remove(args.id);
    return tool.ok(c, .{ .id = args.id, .deleted = true });
}

fn failed(c: *Context, err: anyerror) Result {
    return tool.fail(c, store.message(err) orelse return err);
}
