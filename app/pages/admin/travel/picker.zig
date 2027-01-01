// A small OpenStreetMap map to pick a place on: drag, zoom, click.
const std = @import("std");
const zx = @import("zx");
const geo = @import("../../../travel/geo.zig");

const web = zx.client.web;
const js = zx.client.js;
const gpa = zx.allocator;

const Key = struct { z: u8, x: u32, y: u32 };
const Tile = struct { image: web.HtmlImageElement, on_load: js.Callback, ready: bool = false };
const Spot = struct { x: f64, y: f64 };

const tile_px = 256;
const min_zoom = 1;
const max_zoom = 18;

var canvas: ?web.HtmlCanvasElement = null;
var c2d: web.CanvasRenderingContext2d = undefined;
var callbacks: [5]js.Callback = undefined;
const events = [_][]const u8{ "pointerdown", "pointermove", "pointerup", "pointercancel", "wheel" };

var tiles: std.AutoHashMapUnmanaged(Key, *Tile) = .empty;
/// The middle of the view, with the world 0 to 1 across.
var center: Spot = .{ .x = 0.5, .y = 0.4 };
var zoom: f64 = 2;
var pin: ?geo.Point = null;
var drag: ?Spot = null;
var travelled: f64 = 0;
var queued = false;

pub fn attach(el: web.HtmlCanvasElement) void {
    if (canvas != null) return el.deinit();
    canvas = el;
    c2d = web.context2d(el) orelse return;
    callbacks = .{ .fromFn(down, .{}), .fromFn(move, .{}), .fromFn(up, .{}), .fromFn(up, .{}), .fromFn(wheel, .{}) };
    for (events, callbacks) |name, callback| el.addEventListener(name, callback, null);
}

pub fn detach() void {
    const el = canvas orelse return;
    for (events, callbacks) |name, callback| {
        el.removeEventListener(name, callback, null);
        callback.release();
    }
    el.deinit();
    canvas = null;
    var it = tiles.valueIterator();
    while (it.next()) |t| free(t.*);
    tiles.clearRetainingCapacity();
}

/// Shows `at`, or the whole world, with the pin on it.
pub fn show(at: ?geo.Point, near: f64) void {
    pin = at;
    if (at) |p| {
        center = spot(p);
        zoom = near;
    } else {
        center = .{ .x = 0.7, .y = 0.44 };
        zoom = 2;
    }
    draw();
}

pub fn zoomBy(steps: f64) void {
    zoom = std.math.clamp(@round(zoom + steps), min_zoom, max_zoom);
    draw();
}

/// Puts the pin where `e` clicked; null at the end of a drag.
pub fn pick(e: web.MouseEvent) ?geo.Point {
    if (travelled > 6) return null;
    const at = under(e.offsetX(), e.offsetY());
    pin = place(at);
    draw();
    return pin;
}

fn worldPx() f64 {
    return tile_px * @exp2(zoom);
}

fn spot(p: geo.Point) Spot {
    const s = @sin(std.math.clamp(p.lat, -85, 85) * std.math.pi / 180);
    return .{ .x = p.lng / 360 + 0.5, .y = 0.5 - @log((1 + s) / (1 - s)) / (4 * std.math.pi) };
}

fn place(s: Spot) geo.Point {
    const x = s.x - @floor(s.x);
    return .{ .lat = std.math.atan(std.math.sinh(std.math.pi * (1 - 2 * s.y))) * 180 / std.math.pi, .lng = x * 360 - 180 };
}

fn size() Spot {
    const el = canvas orelse return .{ .x = 0, .y = 0 };
    return .{ .x = @floatFromInt(el.clientWidth()), .y = @floatFromInt(el.clientHeight()) };
}

fn under(x: f64, y: f64) Spot {
    const s = size();
    return .{ .x = center.x + (x - s.x / 2) / worldPx(), .y = std.math.clamp(center.y + (y - s.y / 2) / worldPx(), 0, 1) };
}

fn down(args: []const js.Value) void {
    const e: web.PointerEvent = .{ .h = args[0] };
    drag = .{ .x = e.offsetX(), .y = e.offsetY() };
    travelled = 0;
    if (canvas) |el| el.setPointerCapture(e.pointerId());
}

fn move(args: []const js.Value) void {
    const from = drag orelse return;
    const e: web.PointerEvent = .{ .h = args[0] };
    const to: Spot = .{ .x = e.offsetX(), .y = e.offsetY() };
    travelled += @abs(to.x - from.x) + @abs(to.y - from.y);
    drag = to;
    if (travelled <= 6) return;
    center.x -= (to.x - from.x) / worldPx();
    center.y = std.math.clamp(center.y - (to.y - from.y) / worldPx(), 0, 1);
    center.x -= @floor(center.x);
    draw();
}

fn up(_: []const js.Value) void {
    drag = null;
}

fn wheel(args: []const js.Value) void {
    const e: web.WheelEvent = .{ .h = args[0] };
    e.preventDefault();
    const s = size();
    const x = e.offsetX();
    const y = e.offsetY();
    const fixed = under(x, y);
    zoom = std.math.clamp(zoom - std.math.clamp(e.deltaY(), -60, 60) / 120, min_zoom, max_zoom);
    center = .{ .x = fixed.x - (x - s.x / 2) / worldPx(), .y = std.math.clamp(fixed.y - (y - s.y / 2) / worldPx(), 0, 1) };
    draw();
}

pub fn draw() void {
    if (queued or canvas == null) return;
    queued = true;
    _ = web.window().requestAnimationFrame(.fromFn(paint, .{ .once = true }));
}

fn paint(_: []const js.Value) void {
    queued = false;
    const el = canvas orelse return;
    const s = size();
    if (s.x == 0) return;
    const dpr = @min(2, web.window().devicePixelRatio());
    const w: u32 = @intFromFloat(s.x * dpr);
    const h: u32 = @intFromFloat(s.y * dpr);
    if (el.width() != w) el.setWidth(w);
    if (el.height() != h) el.setHeight(h);
    c2d.setTransform(dpr, 0, 0, dpr, 0, 0);
    c2d.setFillStyle("#aad3df");
    c2d.fillRect(0, 0, s.x, s.y);

    const z: u8 = @intFromFloat(@round(zoom));
    const count: i64 = @as(i64, 1) << @intCast(z);
    const n: f64 = @floatFromInt(count);
    const px = worldPx() / n;
    const left = center.x * n - s.x / 2 / px;
    const top = center.y * n - s.y / 2 / px;
    var y: i64 = @intFromFloat(@floor(top));
    while (@as(f64, @floatFromInt(y)) < top + s.y / px) : (y += 1) {
        if (y < 0 or y >= count) continue;
        var x: i64 = @intFromFloat(@floor(left));
        while (@as(f64, @floatFromInt(x)) < left + s.x / px) : (x += 1) {
            const t = tile(.{ .z = z, .x = @intCast(@mod(x, count)), .y = @intCast(y) }) orelse continue;
            if (t.ready) c2d.drawImage5(t.image, (@as(f64, @floatFromInt(x)) - left) * px, (@as(f64, @floatFromInt(y)) - top) * px, px + 0.5, px + 0.5);
        }
    }

    const at = spot(pin orelse return);
    const dx = at.x - center.x;
    marker(s.x / 2 + (dx - @round(dx)) * worldPx(), s.y / 2 + (at.y - center.y) * worldPx());
}

fn marker(x: f64, y: f64) void {
    c2d.beginPath();
    c2d.arc(x, y - 22, 10, 0.8 * std.math.pi, 0.2 * std.math.pi, false);
    c2d.lineTo(x, y);
    c2d.closePath();
    c2d.setFillStyle("#e5484d");
    c2d.fill(.nonzero);
    c2d.setStrokeStyle("#fff");
    c2d.setLineWidth(2);
    c2d.stroke();
    c2d.beginPath();
    c2d.arc(x, y - 22, 3.5, 0, 2 * std.math.pi, false);
    c2d.setFillStyle("#fff");
    c2d.fill(.nonzero);
}

fn tile(key: Key) ?*Tile {
    if (tiles.get(key)) |t| return t;
    const doc = web.document();
    defer doc.deinit();
    const t = gpa.create(Tile) catch return null;
    t.* = .{ .image = doc.createElement("img", null).as(web.HtmlImageElement), .on_load = .bind(t, loaded, .{}) };
    tiles.put(gpa, key, t) catch {
        free(t);
        return null;
    };
    t.image.addEventListener("load", t.on_load, null);
    var buf: [80]u8 = undefined;
    t.image.setSrc(std.fmt.bufPrint(&buf, "https://tile.openstreetmap.org/{d}/{d}/{d}.png", .{ key.z, key.x, key.y }) catch unreachable);
    return t;
}

fn loaded(t: *Tile, _: []const js.Value) void {
    t.ready = true;
    draw();
}

fn free(t: *Tile) void {
    t.image.removeEventListener("load", t.on_load, null);
    t.on_load.release();
    t.image.deinit();
    gpa.destroy(t);
}
