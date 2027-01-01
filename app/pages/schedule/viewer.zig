// Times in the viewer's zone. The server renders them in Asia/Dhaka, so they
// keep their space hidden until the browser re-renders them.
const std = @import("std");
const zx = @import("zx");
const slots = @import("../../schedule/slots.zig");
const css = zx.style.css(@import("style.zig"));
const js = zx.client.js;
const is_client = zx.platform.role == .client;
const fallback_offset = slots.config.utc_offset_s;

pub fn class(comptime base: []const u8) []const u8 {
    const sep = if (base.len > 0) " " else "";
    return if (is_client) base else base ++ sep ++ css.tz_pending;
}

pub fn offset(unix: i64) i64 {
    if (!is_client) return fallback_offset;
    const date_class = js.global.get(js.Object, "Date") catch return fallback_offset;
    defer date_class.deinit();
    const date = date_class.new(.{unix * std.time.ms_per_s}) catch return fallback_offset;
    defer date.deinit();
    const minutes = date.call(f64, "getTimezoneOffset", .{}) catch return fallback_offset;
    return -@as(i64, @intFromFloat(minutes)) * std.time.s_per_min;
}

pub fn zone(alloc: zx.Allocator) []const u8 {
    if (!is_client) return slots.config.timezone;
    const unknown = "your local time";
    const intl = js.global.get(js.Object, "Intl") catch return unknown;
    defer intl.deinit();
    const format = intl.call(js.Object, "DateTimeFormat", .{}) catch return unknown;
    defer format.deinit();
    const resolved = format.call(js.Object, "resolvedOptions", .{}) catch return unknown;
    defer resolved.deinit();
    return resolved.getAlloc(js.String, alloc, "timeZone") catch unknown;
}

pub fn zoneLabel(alloc: zx.Allocator, unix: i64) []const u8 {
    return alloc.print("{s} ({s})", .{ zone(alloc), offsetLabel(alloc, unix) }) catch "";
}

pub fn offsetLabel(alloc: zx.Allocator, unix: i64) []const u8 {
    return slots.formatOffset(alloc, offset(unix)) catch "";
}

pub fn time(alloc: zx.Allocator, unix: i64) []const u8 {
    return slots.formatTime12(alloc, unix, offset(unix)) catch "";
}

pub fn when(alloc: zx.Allocator, unix: i64) []const u8 {
    const date = slots.formatDate(alloc, unix, offset(unix)) catch "";
    return alloc.print("{s} at {s} ({s})", .{ date, time(alloc, unix), offsetLabel(alloc, unix) }) catch "";
}
