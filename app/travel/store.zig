const std = @import("std");
const zx = @import("zx");
const day = @import("day.zig");
const places = @import("places.zig");
const geo = @import("geo.zig");
const Stop = @import("Stop.zig");

const Row = struct {
    id: i64,
    source: []const u8,
    place: []const u8,
    country: []const u8,
    lat: f64,
    lng: f64,
    arrived_at: i64,
    left_at: i64,
    mode: []const u8,
    route: []const u8,
    home: i64,
    hidden: i64,
    edited: i64,
};

pub fn list(arena: std.mem.Allocator) ![]const Stop {
    const rows = try zx.db.rows(arena, Row,
        \\SELECT id, source, place, country, lat, lng, arrived_at, left_at, mode, route, home, hidden, edited
        \\FROM travel_stops WHERE deleted = 0 ORDER BY arrived_at, id
    , .{});
    const PhotoRow = struct { id: i64, stop_id: i64, width: i64, height: i64 };
    const photos = try zx.db.rows(arena, PhotoRow, "SELECT id, stop_id, width, height FROM travel_photos ORDER BY id", .{});
    const out = try arena.alloc(Stop, rows.len);
    for (rows, out) |r, *s| s.* = .{
        .id = r.id,
        .source = std.meta.stringToEnum(Stop.Source, r.source) orelse .manual,
        .place = r.place,
        .country = r.country,
        .lat = r.lat,
        .lng = r.lng,
        .arrived = r.arrived_at,
        .left = r.left_at,
        .mode = std.meta.stringToEnum(Stop.Mode, r.mode) orelse .auto,
        .route = r.route,
        .home = r.home != 0,
        .hidden = r.hidden != 0,
        .edited = r.edited != 0,
    };
    if (photos.len > 0) for (out) |*s| {
        var own: std.ArrayList(Stop.Photo) = .empty;
        for (photos) |p| if (p.stop_id == s.id) try own.append(arena, .{ .id = p.id, .width = @intCast(p.width), .height = @intCast(p.height) });
        s.photos = own.items;
    };
    return out;
}

/// Saves an import, given as a JSON array of `Stop`s. Importing again keeps names, transport and
/// visibility, leaves edited and deleted stops alone, and drops the rest of what the new file no
/// longer has in its time range. New stops don't come in over an edited one's dates.
pub fn import(json: []const u8) !void {
    if (json.len > 4 * 1024 * 1024) return error.TooLarge;
    _ = try zx.db.run(
        \\DELETE FROM travel_stops WHERE source = 'google' AND edited = 0 AND deleted = 0
        \\  AND origin BETWEEN (SELECT MIN(value ->> 'arrived') FROM json_each(?1)) AND (SELECT MAX(value ->> 'left') FROM json_each(?1))
        \\  AND origin NOT IN (SELECT value ->> 'arrived' FROM json_each(?1))
    , .{json});
    _ = try zx.db.run(
        \\INSERT INTO travel_stops (source, place, country, lat, lng, arrived_at, left_at, mode, route, home, hidden, edited, origin)
        \\SELECT 'google', value ->> 'place', value ->> 'country', value ->> 'lat', value ->> 'lng', value ->> 'arrived', value ->> 'left',
        \\  value ->> 'mode', value ->> 'route', value ->> 'home', value ->> 'hidden', value ->> 'edited', value ->> 'arrived'
        \\FROM json_each(?1) AS s WHERE value ->> 'edited' OR NOT EXISTS (
        \\  SELECT 1 FROM travel_stops t WHERE t.source = 'google' AND t.edited = 1 AND t.deleted = 0
        \\    AND t.origin <> s.value ->> 'arrived' AND t.arrived_at < s.value ->> 'left' AND t.left_at > s.value ->> 'arrived')
        \\ON CONFLICT (origin) DO UPDATE SET
        \\  left_at = excluded.left_at, lat = excluded.lat, lng = excluded.lng, route = excluded.route, home = excluded.home,
        \\  place = iif(excluded.edited, excluded.place, place), country = iif(excluded.edited, excluded.country, country),
        \\  mode = iif(excluded.edited, excluded.mode, mode), edited = excluded.edited
        \\WHERE edited = 0 AND deleted = 0
    , .{json});
}

pub const Entry = struct {
    place: []const u8,
    /// A code or an English name.
    country: []const u8 = "",
    lat: f64,
    lng: f64,
    arrived: []const u8,
    left: []const u8 = "",
    mode: Stop.Mode = .auto,
};

const Checked = struct { place: []const u8, country: []const u8, at: geo.Point, arrived: i64, left: i64 };

/// An entry's dates keep the time of day `was` has on them.
fn check(e: Entry, was: ?Stop) !Checked {
    const place = std.mem.trim(u8, e.place, " \t\r\n");
    if (place.len == 0 or place.len > 80) return error.InvalidPlace;
    const at: geo.Point = .{ .lat = e.lat, .lng = e.lng };
    if (!at.valid() or (at.lat == 0 and at.lng == 0)) return error.InvalidPosition;
    const country = if (e.country.len == 0) "" else places.countryCode(e.country) orelse return error.InvalidCountry;
    const midday = 12 * std.time.s_per_hour;
    const first = day.parse(e.arrived) orelse return error.InvalidDate;
    const last = if (e.left.len == 0) first else day.parse(e.left) orelse return error.InvalidDate;
    if (last < first) return error.InvalidRange;
    const arrived = first + if (was) |s| @mod(s.arrived, std.time.s_per_day) else midday;
    const left = last + if (was) |s| @mod(s.left, std.time.s_per_day) else midday;
    return .{ .place = place, .country = country, .at = at, .arrived = arrived, .left = @max(arrived, left) };
}

fn nearHome(stops: []const Stop, at: geo.Point) bool {
    return for (stops) |s| {
        if (s.home and s.point().km(at) < 35) break true;
    } else false;
}

pub fn add(arena: std.mem.Allocator, e: Entry) !void {
    const c = try check(e, null);
    _ = try zx.db.run(
        \\INSERT INTO travel_stops (place, country, lat, lng, arrived_at, left_at, mode, home) VALUES (?1, ?2, ?3, ?4, ?5, ?6, ?7, ?8)
    , .{ c.place, c.country, c.at.lat, c.at.lng, c.arrived, c.left, @tagName(e.mode), @intFromBool(nearHome(try list(arena), c.at)) });
}

pub fn edit(arena: std.mem.Allocator, id: i64, e: Entry) !void {
    const stops = try list(arena);
    const was = for (stops) |s| {
        if (s.id == id) break s;
    } else return error.NotFound;
    const c = try check(e, was);

    // A recorded track only fits the two places it was recorded between.
    const moved = was.point().km(c.at) > 5;
    const reordered = before(stops, id, was.arrived) != before(stops, id, c.arrived);
    if (moved or reordered) for ([_]i64{ was.arrived, c.arrived }) |arrived| {
        _ = try zx.db.run(
            \\UPDATE travel_stops SET route = '' WHERE id = (
            \\  SELECT id FROM travel_stops WHERE deleted = 0 AND id <> ?1 AND arrived_at > ?2 ORDER BY arrived_at, id LIMIT 1)
        , .{ id, arrived });
    };
    _ = try zx.db.run(
        \\UPDATE travel_stops SET place = ?2, country = ?3, lat = ?4, lng = ?5, arrived_at = ?6, left_at = ?7, mode = ?8, home = ?9,
        \\  route = iif(?10, '', route), edited = 1 WHERE id = ?1
    , .{ id, c.place, c.country, c.at.lat, c.at.lng, c.arrived, c.left, @tagName(e.mode), @intFromBool(nearHome(stops, c.at)), @intFromBool(moved or reordered) });
}

fn before(stops: []const Stop, id: i64, arrived: i64) i64 {
    var found: i64 = 0;
    for (stops) |s| {
        if (s.id != id and s.arrived <= arrived) found = s.id;
    }
    return found;
}

pub const Change = struct { place: ?[]const u8 = null, mode: ?Stop.Mode = null, hidden: ?bool = null };

pub fn update(id: i64, c: Change) !void {
    if (c.place) |raw| {
        const place = std.mem.trim(u8, raw, " \t\r\n");
        if (place.len == 0 or place.len > 80) return error.InvalidPlace;
        _ = try zx.db.run("UPDATE travel_stops SET place = ?2 WHERE id = ?1", .{ id, place });
    }
    if (c.mode) |mode| _ = try zx.db.run("UPDATE travel_stops SET mode = ?2 WHERE id = ?1", .{ id, @tagName(mode) });
    if (c.hidden) |hidden| _ = try zx.db.run("UPDATE travel_stops SET hidden = ?2 WHERE id = ?1", .{ id, @intFromBool(hidden) });
}

/// The row stays, for `restore` and so that an import doesn't bring the stop back.
pub fn remove(id: i64) !void {
    _ = try zx.db.run("UPDATE travel_stops SET deleted = 1 WHERE id = ?1", .{id});
}

pub fn restore(id: i64) !void {
    _ = try zx.db.run("UPDATE travel_stops SET deleted = 0 WHERE id = ?1", .{id});
}

pub const max_photos = 8;

/// Keeps a JPEG of a stop, which from then on counts as edited.
pub fn addPhoto(arena: std.mem.Allocator, stop: i64, bytes: []const u8, width: u32, height: u32) !void {
    if (!std.mem.startsWith(u8, bytes, "\xFF\xD8\xFF") or bytes.len > 5 * 1024 * 1024 or width == 0 or height == 0 or width > 8192 or height > 8192) return error.InvalidPhoto;
    const s = for (try list(arena)) |s| {
        if (s.id == stop) break s;
    } else return error.NotFound;
    if (s.photos.len >= max_photos) return error.TooManyPhotos;
    const key = try arena.print("travel/{d}-{x}.jpg", .{ stop, std.hash.Wyhash.hash(0, bytes) });
    try zx.bucket.put(arena, key, bytes, .{ .content_type = "image/jpeg" });
    _ = try zx.db.run("INSERT INTO travel_photos (stop_id, key, width, height) VALUES (?1, ?2, ?3, ?4) ON CONFLICT (key) DO NOTHING", .{ stop, key, width, height });
    _ = try zx.db.run("UPDATE travel_stops SET edited = 1 WHERE id = ?1", .{stop});
}

pub fn photo(arena: std.mem.Allocator, id: i64) !?[]const u8 {
    const object = try zx.bucket.get(arena, try photoKey(arena, id) orelse return null, .{}) orelse return null;
    return object.body;
}

pub fn removePhoto(arena: std.mem.Allocator, id: i64) !void {
    const key = try photoKey(arena, id) orelse return;
    _ = try zx.db.run("DELETE FROM travel_photos WHERE id = ?1", .{id});
    try zx.bucket.delete(arena, key);
}

fn photoKey(arena: std.mem.Allocator, id: i64) !?[]const u8 {
    const rows = try zx.db.rows(arena, struct { key: []const u8 }, "SELECT key FROM travel_photos WHERE id = ?1", .{id});
    return if (rows.len > 0) rows[0].key else null;
}

/// What to tell the owner; null for unexpected errors.
pub fn message(err: anyerror) ?[]const u8 {
    return switch (err) {
        error.InvalidPlace => "Give the place a name of up to 80 characters.",
        error.InvalidPosition => "Pick the place from the list or on the map.",
        error.InvalidCountry => "Use a country's name or two-letter code.",
        error.InvalidDate => "Dates must be YYYY-MM-DD.",
        error.InvalidRange => "The departure is before the arrival.",
        error.NotFound => "That stop no longer exists.",
        error.InvalidPhoto => "That photo can't be used. Try another one.",
        error.TooManyPhotos => "A place can have up to 8 photos.",
        error.TooLarge => "That timeline is too large to save.",
        else => null,
    };
}
