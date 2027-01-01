// Everything on top of the globe: outlines, routes, the vehicle and captions, on a 2D canvas.
const std = @import("std");
const zx = @import("zx");
const geo = @import("../../../../travel/geo.zig");
const places = @import("../../../../travel/places.zig");
const day = @import("../../../../travel/day.zig");
const Film = @import("../../../../travel/Film.zig");
const View = @import("View.zig");
const Borders = @import("Borders.zig");
const Photos = @import("Photos.zig");

const web = zx.client.web;
const smooth = geo.smooth;
const Moment = Film.Moment;
const Leg = Film.Leg;
const C = web.CanvasRenderingContext2d;

const accent = "#ffb347";
const accent_deep = "#ff7a18";
const fonts = "Geist, Inter, ui-sans-serif, system-ui, -apple-system, 'Segoe UI', Roboto, 'Apple Color Emoji', 'Segoe UI Emoji', sans-serif";

pub const Text = struct {
    title: []const u8,
    subtitle: []const u8,
    credit: []const u8,
    stats: bool,
};

const Painter = struct {
    c: C,
    v: View,
    f: Film,
    m: Moment,
    /// One design pixel at 1080 across the shorter side.
    k: f64,
    arena: std.mem.Allocator,

    fn font(p: Painter, weight: u32, size: f64) void {
        p.c.setFont(p.arena.print("{d} {d:.1}px {s}", .{ weight, size * p.k, fonts }) catch return);
    }

    fn textWidth(p: Painter, s: []const u8) f64 {
        const t = p.c.measureText(s);
        defer t.deinit();
        return t.width();
    }

    /// Shrinks from `size` until `s` fits `room`, and returns the size used.
    fn fit(p: Painter, s: []const u8, weight: u32, size: f64, room: f64) f64 {
        p.font(weight, size);
        const w = p.textWidth(s);
        const used = if (w > room) size * room / w else size;
        p.font(weight, used);
        return used;
    }

    fn shadow(p: Painter, on: bool) void {
        p.c.setShadowColor(if (on) "rgba(0,0,0,0.55)" else "rgba(0,0,0,0)");
        p.c.setShadowBlur(if (on) 18 * p.k else 0);
        p.c.setShadowOffsetY(if (on) 2 * p.k else 0);
    }

    fn portrait(p: Painter) bool {
        return p.v.height > p.v.width * 1.2;
    }

    fn margin(p: Painter) f64 {
        return 64 * p.k;
    }
};

pub fn draw(arena: std.mem.Allocator, c: C, v: View, f: Film, m: Moment, borders: *Borders, photos: *Photos, text: Text) void {
    const p: Painter = .{ .c = c, .v = v, .f = f, .m = m, .k = @min(v.width, v.height) / 1080, .arena = arena };
    c.setLineJoin(.round);
    c.setLineCap(.round);
    outlines(p, borders);
    routes(p);
    labels(p);
    if (m.leg) |i| vehicle(p, f.legs[i]);
    shades(p);
    prints(p, photos);
    if (m.title_alpha > 0) title(p, text);
    if (m.caption_alpha > 0) caption(p);
    if (m.leg_alpha > 0) legCaption(p);
    if (text.stats) counters(p);
    if (m.outro_alpha > 0) outro(p, text);
    credit(p, text.credit);
    c.setGlobalAlpha(1);
}

fn outlines(p: Painter, borders: *Borders) void {
    const c = p.c;
    for (p.f.nodes[0..p.m.reached], 0..) |n, i| {
        for (p.f.nodes[0..i]) |before| {
            if (std.mem.eql(u8, before.country, n.country)) break;
        } else {
            c.beginPath();
            for (borders.rings(n.country)) |ring| trace(p, ring);
            c.setGlobalAlpha(0.16);
            c.setStrokeStyle(accent);
            c.setLineWidth(9 * p.k);
            c.stroke();
            c.setGlobalAlpha(0.6);
            c.setStrokeStyle("#fff3dc");
            c.setLineWidth(1.6 * p.k);
            c.stroke();
        }
    }
}

fn trace(p: Painter, line: []const geo.Vec3) void {
    var pen = false;
    var last: View.Pixel = .{ .x = 0, .y = 0 };
    for (line, 0..) |point, i| {
        const q = p.v.project(point) orelse {
            pen = false;
            continue;
        };
        // Far offscreen, coordinates would only cost time.
        if (@abs(q.x) > p.v.width * 4 or @abs(q.y) > p.v.height * 4) {
            pen = false;
            continue;
        }
        if (!pen) p.c.moveTo(q.x, q.y) else {
            if (i + 1 < line.len and @abs(q.x - last.x) + @abs(q.y - last.y) < 1.5) continue;
            p.c.lineTo(q.x, q.y);
        }
        last = q;
        pen = true;
    }
}

fn traceLeg(p: Painter, leg: Leg, to: f64) void {
    const n = leg.line.len - 1;
    var points: [160]geo.Vec3 = undefined;
    var count: usize = 0;
    for (0..n + 1) |i| {
        const s = @as(f64, @floatFromInt(i)) / @as(f64, @floatFromInt(n));
        if (s >= to) break;
        points[count] = leg.above(s);
        count += 1;
    }
    points[count] = leg.above(to);
    trace(p, points[0 .. count + 1]);
}

fn routes(p: Painter) void {
    const c = p.c;
    const done = if (p.m.reached == 0) 0 else p.m.node;
    if (done > 0) {
        c.beginPath();
        for (p.f.legs[0..done]) |leg| traceLeg(p, leg, 1);
        c.setStrokeStyle(accent_deep);
        c.setGlobalAlpha(0.22);
        c.setLineWidth(9 * p.k);
        c.stroke();
        c.setStrokeStyle(accent);
        c.setGlobalAlpha(0.8);
        c.setLineWidth(2.6 * p.k);
        c.stroke();
    }
    const i = p.m.leg orelse return;
    const leg = p.f.legs[i];
    if (leg.mode == .flight) {
        c.beginPath();
        trace(p, leg.line);
        c.setGlobalAlpha(0.35);
        c.setStrokeStyle("#ffffff");
        c.setLineWidth(1.6 * p.k);
        c.setLineDash(&[_]f64{ 7 * p.k, 9 * p.k });
        c.stroke();
        c.setLineDash(&[_]f64{});
    }
    c.beginPath();
    traceLeg(p, leg, p.m.along);
    for ([_]f64{ 26, 13, 5.5 }, [_]f64{ 0.16, 0.38, 1 }, [_][]const u8{ accent_deep, accent, "#fff6e6" }) |width, alpha, color| {
        c.setGlobalAlpha(alpha);
        c.setStrokeStyle(color);
        c.setLineWidth(width * p.k);
        c.stroke();
    }
}

fn dot(p: Painter, x: f64, y: f64, r: f64, color: []const u8, alpha: f64) void {
    p.c.setGlobalAlpha(alpha);
    p.c.setFillStyle(color);
    p.c.beginPath();
    p.c.arc(x, y, r * p.k, 0, 2 * std.math.pi, null);
    p.c.fill(null);
}

const Box = struct { x: f64, y: f64, w: f64, h: f64 };

fn labels(p: Painter) void {
    const c = p.c;
    var boxes: [48]Box = undefined;
    var used: usize = 0;
    const seen = p.m.reached;
    // The latest places get room for their names first.
    var i = seen;
    while (i > 0) {
        i -= 1;
        const n = p.f.nodes[i];
        const again = for (p.f.nodes[i + 1 .. seen]) |later| {
            if (std.mem.eql(u8, later.place, n.place) and std.mem.eql(u8, later.country, n.country)) break true;
        } else false;
        if (again) continue;
        const at = p.v.project(n.at) orelse continue;
        if (at.x < 0 or at.y < 0 or at.x > p.v.width or at.y > p.v.height) continue;

        const here = i == p.m.node and p.m.leg == null and p.m.outro_alpha == 0;
        if (here) {
            const t = (@mod(@as(f64, @floatFromInt(i)) + pulse(p), 1));
            dot(p, at.x, at.y, 14 + 46 * t, accent, 0.45 * (1 - t));
        }
        dot(p, at.x, at.y, if (here) 13 else 8, "#ffffff", 1);
        dot(p, at.x, at.y, if (here) 8 else 4.5, accent_deep, 1);

        if (here or used == boxes.len) continue;
        p.font(600, 24);
        const box: Box = .{ .x = at.x + 16 * p.k, .y = at.y - 16 * p.k, .w = p.textWidth(n.place), .h = 32 * p.k };
        const clear = for (boxes[0..used]) |b| {
            if (box.x < b.x + b.w and b.x < box.x + box.w and box.y < b.y + b.h and b.y < box.y + box.h) break false;
        } else true;
        if (!clear) continue;
        boxes[used] = box;
        used += 1;
        c.setTextAlign(.left);
        c.setTextBaseline(.middle);
        c.setGlobalAlpha(0.95);
        c.setLineWidth(5 * p.k);
        c.setStrokeStyle("rgba(5,10,22,0.7)");
        c.strokeText(n.place, box.x, at.y, null);
        c.setFillStyle("#ffffff");
        c.fillText(n.place, box.x, at.y, null);
    }
}

fn pulse(p: Painter) f64 {
    const n = p.f.nodes[p.m.node];
    const span: f64 = @floatFromInt(@max(1, n.left - n.arrived));
    return @as(f64, @floatFromInt(p.m.now - n.arrived)) / span * @max(1, @round((n.t1 - n.t0) / 1.1));
}

fn vehicle(p: Painter, leg: Leg) void {
    const c = p.c;
    const s = p.m.along;
    const at = p.v.project(leg.above(s)) orelse return;
    const a = p.v.project(leg.above(@max(0, s - 0.012))) orelse return;
    const b = p.v.project(leg.above(@min(1, s + 0.012))) orelse return;
    const heading = std.math.atan2(b.y - a.y, b.x - a.x);
    const size = p.k * smooth(0, 0.03, s) * (1 - smooth(0.975, 1, s));
    if (size <= 0) return;

    c.save();
    defer c.restore();
    c.setGlobalAlpha(1);
    c.translate(at.x, at.y);
    c.rotate(heading);
    c.setShadowColor("rgba(0,0,0,0.5)");
    c.setShadowBlur(16 * p.k);
    c.setShadowOffsetY(8 * p.k);
    c.setFillStyle("#ffffff");
    if (leg.mode == .flight) {
        c.scale(size * 2.5, size * 2.5);
        c.beginPath();
        for (plane, 0..) |q, i| if (i == 0) c.moveTo(q[0], q[1]) else c.lineTo(q[0], q[1]);
        var i = plane.len;
        while (i > 0) {
            i -= 1;
            c.lineTo(plane[i][0], -plane[i][1]);
        }
        c.closePath();
        c.fill(null);
        return;
    }
    c.scale(size, size);
    c.beginPath();
    c.arc(0, 0, 25, 0, 2 * std.math.pi, null);
    c.fill(null);
    c.setShadowColor("rgba(0,0,0,0)");
    c.setFillStyle(accent_deep);
    c.beginPath();
    c.moveTo(15, 0);
    c.lineTo(-10, 11);
    c.lineTo(-5, 0);
    c.lineTo(-10, -11);
    c.closePath();
    c.fill(null);
}

/// The lower half, nose to tail.
const plane = [_][2]f64{
    .{ 17, 0 },   .{ 15.5, 1.3 }, .{ 12, 1.9 },  .{ 5, 2 },     .{ -4, 14.5 }, .{ -7, 14.5 },
    .{ -2.5, 2 }, .{ -10, 1.6 },  .{ -13.5, 6 }, .{ -15.5, 6 }, .{ -14, 0.6 },
};

fn shades(p: Painter) void {
    const c = p.c;
    const h = p.v.height;
    c.setGlobalAlpha(0.75);
    const low = c.createLinearGradient(0, h * 0.66, 0, h);
    defer low.deinit();
    low.addColorStop(0, "rgba(3,7,18,0)");
    low.addColorStop(1, "rgba(3,7,18,0.85)");
    c.setFillStyle(low);
    c.fillRect(0, h * 0.66, p.v.width, h * 0.34);
    const top = c.createLinearGradient(0, 0, 0, h * 0.18);
    defer top.deinit();
    top.addColorStop(0, "rgba(3,7,18,0.6)");
    top.addColorStop(1, "rgba(3,7,18,0)");
    c.setFillStyle(top);
    c.fillRect(0, 0, p.v.width, h * 0.18);
}

/// A place's photos, dropped on a pile one after the other.
fn prints(p: Painter, photos: *Photos) void {
    const c = p.c;
    const n = p.f.nodes[p.m.node];
    const t = p.m.time;
    if (n.photos.len == 0 or p.m.leg != null or t < n.t0 or t >= n.t1) return;
    const slot = n.photoAt(1) - n.photoAt(0);
    const enter = @min(0.5, slot * 0.4);
    const leave = smooth(n.t1 - @min(0.4, slot * 0.3), n.t1, t);
    const w = p.v.width;
    const h = p.v.height;
    const x, const y, const room_w, const room_h = if (p.portrait())
        .{ w * 0.5, h * 0.37, w * 0.8, h * 0.4 }
    else if (w > h * 1.2) .{ w * 0.7, h * 0.47, w * 0.46, h * 0.6 } else .{ w * 0.6, h * 0.46, w * 0.62, h * 0.56 };

    var last: usize = 0;
    while (last + 1 < n.photos.len and t >= n.photoAt(last + 1)) last += 1;
    for (n.photos[0 .. last + 1], 0..) |photo, i| {
        if (i + 3 < last + 1) continue;
        const image = photos.get(photo.id) orelse continue;
        const age = t - n.photoAt(i);
        if (age < 0) break;
        const in = 1 - std.math.pow(f64, 1 - std.math.clamp(age / enter, 0, 1), 3);
        const iw: f64 = @floatFromInt(photo.width);
        const ih: f64 = @floatFromInt(photo.height);
        const fit = @min(room_w / iw, room_h / ih) * (1.12 - 0.12 * in + 0.012 * @min(age, 3));
        const pw = iw * fit;
        const ph = ih * fit;
        const edge = 13 * p.k;
        const tilts = [_]f64{ -0.035, 0.028, -0.015, 0.045 };
        c.save();
        defer c.restore();
        c.setGlobalAlpha(@min(1, in * 1.6) * (1 - leave));
        c.translate(x, y + (1 - in) * 0.16 * h - leave * 0.05 * h);
        c.rotate(tilts[i % tilts.len] + (1 - in) * 0.12);
        c.setShadowColor("rgba(0,0,0,0.5)");
        c.setShadowBlur(38 * p.k);
        c.setShadowOffsetY(14 * p.k);
        c.setFillStyle("#ffffff");
        c.fillRect(-pw / 2 - edge, -ph / 2 - edge, pw + 2 * edge, ph + 2 * edge);
        c.setShadowColor("rgba(0,0,0,0)");
        c.drawImage5(image, -pw / 2, -ph / 2, pw, ph);
    }
}

fn title(p: Painter, text: Text) void {
    const c = p.c;
    const x = p.v.width / 2;
    const y = p.v.height / 2;
    const a = p.m.title_alpha;
    c.setTextAlign(.center);
    c.setTextBaseline(.alphabetic);
    p.shadow(true);
    defer p.shadow(false);
    c.setGlobalAlpha(a);
    c.setFillStyle("#ffffff");
    _ = p.fit(text.title, 700, 118, p.v.width - 2 * p.margin());
    c.fillText(text.title, x, y + (1 - a) * 24 * p.k, null);
    c.setGlobalAlpha(a * 0.85);
    p.font(500, 36);
    c.fillText(text.subtitle, x, y + 68 * p.k + (1 - a) * 24 * p.k, null);
}

fn floor(p: Painter) f64 {
    return p.v.height - (if (p.portrait()) 230 * p.k else p.margin() + 12 * p.k);
}

fn caption(p: Painter) void {
    const c = p.c;
    const n = p.f.nodes[p.m.caption];
    const a = p.m.caption_alpha;
    const x = p.margin();
    const y = floor(p) + (1 - a) * 22 * p.k;
    c.setTextAlign(.left);
    c.setTextBaseline(.alphabetic);
    p.shadow(true);
    defer p.shadow(false);
    c.setGlobalAlpha(a);
    c.setFillStyle("#ffffff");
    _ = p.fit(n.place, 700, 86, p.v.width - 2 * p.margin());
    c.fillText(n.place, x, y - 50 * p.k, null);

    var buf: [8]u8 = undefined;
    const line = p.arena.print("{s} {s}  ·  {s}", .{
        places.flag(&buf, n.country),
        places.countryName(n.country),
        day.range(p.arena, n.arrived, n.left),
    }) catch return;
    c.setGlobalAlpha(a * 0.9);
    _ = p.fit(line, 500, 34, p.v.width - 2 * p.margin());
    c.fillText(line, x, y, null);
}

fn legCaption(p: Painter) void {
    const c = p.c;
    const i = p.m.leg orelse return;
    const leg = p.f.legs[i];
    const x = p.margin();
    const y = floor(p);
    c.setTextAlign(.left);
    c.setTextBaseline(.alphabetic);
    p.shadow(true);
    defer p.shadow(false);
    c.setGlobalAlpha(p.m.leg_alpha);
    c.setFillStyle("#ffffff");
    const line = p.arena.print("{s}  →  {s}", .{ p.f.nodes[i].place, p.f.nodes[i + 1].place }) catch return;
    _ = p.fit(line, 600, 48, p.v.width - 2 * p.margin());
    c.fillText(line, x, y - 46 * p.k, null);
    c.setGlobalAlpha(p.m.leg_alpha * 0.9);
    c.setFillStyle(accent);
    p.font(600, 30);
    c.fillText(p.arena.print("{s}  ·  {s} km", .{ leg.mode.label(), thousands(p.arena, leg.km) }) catch return, x, y, null);
}

fn counters(p: Painter) void {
    const a = (1 - p.m.title_alpha) * (1 - p.m.outro_alpha) * @as(f64, if (p.m.reached == 0) 0 else 1);
    if (a <= 0) return;
    const c = p.c;
    const x = p.v.width - p.margin();
    const y = p.margin() + (if (p.portrait()) 110 * p.k else 24 * p.k);
    c.setTextAlign(.right);
    c.setTextBaseline(.alphabetic);
    p.shadow(true);
    defer p.shadow(false);
    c.setGlobalAlpha(a);
    c.setFillStyle("#ffffff");
    p.font(700, 40);
    c.fillText(day.monthYear(p.arena, p.m.now), x, y, null);
    c.setGlobalAlpha(a * 0.85);
    p.font(500, 28);
    c.fillText(p.arena.print("{s} km", .{thousands(p.arena, p.m.km)}) catch return, x, y + 42 * p.k, null);
}

fn outro(p: Painter, text: Text) void {
    const c = p.c;
    const a = p.m.outro_alpha;
    const w = p.v.width;
    const h = p.v.height;
    const s = p.f.stats;
    c.setGlobalAlpha(a * 0.5);
    c.setFillStyle("#030712");
    c.fillRect(0, 0, w, h);

    p.shadow(true);
    defer p.shadow(false);
    c.setTextAlign(.center);
    c.setTextBaseline(.alphabetic);
    c.setFillStyle("#ffffff");
    c.setGlobalAlpha(a);
    const mid = h / 2;
    _ = p.fit(text.title, 700, 92, w - 2 * p.margin());
    c.fillText(text.title, w / 2, mid - 150 * p.k, null);

    const facts = [_]struct { []const u8, []const u8 }{
        .{ thousands(p.arena, s.km), "km" },
        .{ thousands(p.arena, @floatFromInt(s.countries.len)), if (s.countries.len == 1) "country" else "countries" },
        .{ thousands(p.arena, @floatFromInt(s.places)), if (s.places == 1) "place" else "places" },
        .{ thousands(p.arena, @floatFromInt(s.flights)), if (s.flights == 1) "flight" else "flights" },
    };
    const step = @min((w - 2 * p.margin()) / facts.len, 300 * p.k);
    for (facts, 0..) |fact, i| {
        const x = w / 2 + (@as(f64, @floatFromInt(i)) - @as(f64, facts.len - 1) / 2) * step;
        c.setFillStyle(accent);
        c.setGlobalAlpha(a);
        _ = p.fit(fact[0], 700, 84, step * 0.9);
        c.fillText(fact[0], x, mid + 20 * p.k, null);
        c.setFillStyle("#ffffff");
        c.setGlobalAlpha(a * 0.85);
        p.font(500, 30);
        c.fillText(fact[1], x, mid + 66 * p.k, null);
    }

    var flags: std.ArrayList(u8) = .empty;
    for (s.countries) |country| {
        var buf: [8]u8 = undefined;
        flags.appendSlice(p.arena, places.flag(&buf, country)) catch return;
        flags.append(p.arena, ' ') catch return;
    }
    const row = std.mem.trim(u8, flags.items, " ");
    c.setGlobalAlpha(a);
    _ = p.fit(row, 400, 60, w - 2 * p.margin());
    c.fillText(row, w / 2, mid + 176 * p.k, null);
}

fn credit(p: Painter, text: []const u8) void {
    const c = p.c;
    c.setTextAlign(.right);
    c.setTextBaseline(.alphabetic);
    c.setGlobalAlpha(0.6);
    c.setFillStyle("#ffffff");
    p.font(400, 14);
    c.fillText(text, p.v.width - 20 * p.k, p.v.height - 16 * p.k, null);
}

fn thousands(arena: std.mem.Allocator, value: f64) []const u8 {
    const digits = arena.print("{d}", .{@as(u64, @intFromFloat(@round(@max(0, value))))}) catch return "";
    var out: std.ArrayList(u8) = .empty;
    for (digits, 0..) |ch, i| {
        if (i > 0 and (digits.len - i) % 3 == 0) out.append(arena, ',') catch return digits;
        out.append(arena, ch) catch return digits;
    }
    return out.items;
}
