// The globe, drawn with WebGL2 from web-mercator tiles at the detail each part of the view needs.
const std = @import("std");
const zx = @import("zx");
const travel = @import("../../../../travel.zig");
const View = @import("View.zig");

const web = zx.client.web;
const js = zx.client.js;
const geo = travel.geo;
const Vec3 = geo.Vec3;
const GL = web.WebGl2RenderingContext;
const Globe = @This();

pub const Style = enum {
    satellite,
    relief,
    night,

    pub fn label(s: Style) []const u8 {
        return switch (s) {
            .satellite => "Satellite",
            .relief => "Blue Marble",
            .night => "City lights",
        };
    }

    pub fn credit(s: Style) []const u8 {
        return switch (s) {
            .satellite => "EOxCloudless https://cloudless.eox.at by EOX IT Services GmbH (Contains modified Copernicus Sentinel data 2024)",
            .relief => "NASA Blue Marble · NASA GIBS",
            .night => "NASA Black Marble · NASA GIBS",
        };
    }

    /// The camera stays high enough for the imagery to look sharp.
    pub fn stopKm(s: Style) f64 {
        return if (s == .satellite) 170 else 620;
    }

    fn maxZoom(s: Style) u5 {
        return if (s == .satellite) 11 else 8;
    }

    fn url(s: Style, buf: []u8, k: Key) []const u8 {
        const args = .{ k.z, k.y, k.x };
        return (switch (s) {
            .satellite => std.fmt.bufPrint(buf, "https://tiles.maps.eox.at/wmts/1.0.0/s2cloudless-2024_3857/default/g/{d}/{d}/{d}.jpg", args),
            .relief => std.fmt.bufPrint(buf, "https://gibs.earthdata.nasa.gov/wmts/epsg3857/best/BlueMarble_ShadedRelief_Bathymetry/default/GoogleMapsCompatible_Level8/{d}/{d}/{d}.jpeg", args),
            .night => std.fmt.bufPrint(buf, "https://gibs.earthdata.nasa.gov/wmts/epsg3857/best/VIIRS_Black_Marble/default/2016-01-01/GoogleMapsCompatible_Level8/{d}/{d}/{d}.png", args),
        }) catch unreachable;
    }
};

const Key = packed struct(u64) { z: u8, x: u28, y: u28 };

const Tile = struct {
    globe: *Globe,
    key: Key,
    state: enum { idle, loading, ready, failed } = .idle,
    texture: ?web.WebGlTexture = null,
    image: ?web.HtmlImageElement = null,
    on_load: js.Callback = undefined,
    on_error: js.Callback = undefined,
    tries: u8 = 0,
    used: u32 = 0,
    /// The map style changed while it loaded.
    orphan: bool = false,
};

// The tile servers are free and rate limited.
const max_loading = 8;
const max_tries = 6;
const max_tiles = 1000;
const grid = 24;

gpa: std.mem.Allocator,
canvas: web.HtmlCanvasElement,
gl: GL,
style: Style = .satellite,
tiles: std.AutoHashMapUnmanaged(Key, *Tile) = .empty,
loading: u32 = 0,
failed: u32 = 0,
frame: u32 = 0,
missing: u32 = 0,
/// After an error every request waits, longer each time in a row.
paused_until: f64 = 0,
errors: u32 = 0,
/// Told when a tile arrives or fails.
on_change: *const fn () void,

anisotropy: f32 = 0,
sky: web.WebGlProgram,
ground: web.WebGlProgram,
sky_u: SkyUniforms,
ground_u: GroundUniforms,
sky_vao: web.WebGlVertexArrayObject,
ground_vao: web.WebGlVertexArrayObject,

const Loc = ?web.WebGlUniformLocation;
const SkyUniforms = struct { eye: Loc, right: Loc, up: Loc, back: Loc, size: Loc, focal: Loc, sun: Loc, base: Loc, glow: Loc };
const GroundUniforms = struct { eye: Loc, right: Loc, up: Loc, back: Loc, lens: Loc, tile: Loc, crop: Loc, sun: Loc, shade: Loc, glow: Loc, tone: Loc };

pub fn create(gpa: std.mem.Allocator, on_change: *const fn () void) !*Globe {
    const doc = web.document();
    defer doc.deinit();
    const canvas = doc.createElement("canvas", null).as(web.HtmlCanvasElement);
    const gl = web.contextWebgl2(canvas, .{ .alpha = false, .antialias = true, .depth = false, .powerPreference = "high-performance" }) orelse return error.NoWebGl;

    const sky = try program(gpa, gl, sky_vertex, sky_fragment);
    const ground = try program(gpa, gl, ground_vertex, ground_fragment);
    const g = try gpa.create(Globe);
    g.* = .{
        .gpa = gpa,
        .canvas = canvas,
        .gl = gl,
        .on_change = on_change,
        .sky = sky,
        .ground = ground,
        .sky_u = uniforms(SkyUniforms, gl, sky),
        .ground_u = uniforms(GroundUniforms, gl, ground),
        .sky_vao = gl.createVertexArray(),
        .ground_vao = gl.createVertexArray(),
    };

    if (@backingInt(gl.getExtension("EXT_texture_filter_anisotropic")) > 1) g.anisotropy = 8;

    gl.bindVertexArray(g.ground_vao);
    var points: [(grid + 1) * (grid + 1) * 2]f32 = undefined;
    for (0..grid + 1) |y| for (0..grid + 1) |x| {
        const i = (y * (grid + 1) + x) * 2;
        points[i] = @as(f32, @floatFromInt(x)) / grid;
        points[i + 1] = @as(f32, @floatFromInt(y)) / grid;
    };
    var order: [grid * grid * 6]u16 = undefined;
    for (0..grid) |y| for (0..grid) |x| {
        const a: u16 = @intCast(y * (grid + 1) + x);
        const c = a + grid + 1;
        order[(y * grid + x) * 6 ..][0..6].* = .{ a, c, a + 1, a + 1, c, c + 1 };
    };
    gl.bindBuffer(GL.array_buffer, gl.createBuffer());
    gl.bufferDataWithSrcData(GL.array_buffer, &points, GL.static_draw);
    gl.bindBuffer(GL.element_array_buffer, gl.createBuffer());
    gl.bufferDataWithSrcData(GL.element_array_buffer, &order, GL.static_draw);
    gl.enableVertexAttribArray(0);
    gl.vertexAttribPointer(0, 2, GL.float, false, 0, 0);
    gl.enable(GL.cull_face);
    return g;
}

fn program(gpa: std.mem.Allocator, gl: GL, vertex: []const u8, fragment: []const u8) !web.WebGlProgram {
    const p = gl.createProgram();
    for ([_]u32{ GL.vertex_shader, GL.fragment_shader }, [_][]const u8{ vertex, fragment }) |kind, source| {
        const shader = gl.createShader(kind) orelse return error.NoWebGl;
        defer shader.deinit();
        gl.shaderSource(shader, source);
        gl.compileShader(shader);
        gl.attachShader(p, shader);
        const log = (gl.getShaderInfoLog(gpa, shader) catch null) orelse continue;
        defer gpa.free(log);
        if (log.len > 1) std.log.err("travel: shader: {s}", .{log});
    }
    gl.linkProgram(p);
    return p;
}

fn uniforms(comptime T: type, gl: GL, p: web.WebGlProgram) T {
    var out: T = undefined;
    inline for (@typeInfo(T).@"struct".field_names) |name| @field(out, name) = gl.getUniformLocation(p, name);
    return out;
}

pub fn setStyle(g: *Globe, style: Style) void {
    if (g.style == style) return;
    g.style = style;
    var it = g.tiles.valueIterator();
    while (it.next()) |t| {
        if (t.*.state == .loading) t.*.orphan = true else g.destroy(t.*);
    }
    g.tiles.clearRetainingCapacity();
    g.failed = 0;
}

fn destroy(g: *Globe, t: *Tile) void {
    if (t.texture) |texture| {
        g.gl.deleteTexture(texture);
        texture.deinit();
    }
    g.gpa.destroy(t);
}

pub fn waiting(g: *Globe) bool {
    return web.window().performance().now() < g.paused_until;
}

pub fn resize(g: *Globe, width: u32, height: u32) void {
    if (g.canvas.width() == width and g.canvas.height() == height) return;
    g.canvas.setWidth(width);
    g.canvas.setHeight(height);
}

/// Starts loading what `v` needs, without drawing. Returns how many tiles are still to come.
pub fn prepare(g: *Globe, v: View) u32 {
    g.missing = 0;
    var walk: Walk = .init(g, v, false);
    walk.visit(0, 0, 0);
    return g.missing;
}

pub fn draw(g: *Globe, v: View) void {
    const gl = g.gl;
    g.frame += 1;
    g.missing = 0;
    const km = v.heightKm();
    const sun = geo.normalize(geo.scale(v.camera.target, 0.8) - geo.scale(v.right, 0.62) + geo.scale(v.up, 0.4));
    const glow: Vec3 = if (g.style == .night) .{ 0.16, 0.34, 0.75 } else .{ 0.32, 0.6, 1.0 };

    gl.viewport(0, 0, @intFromFloat(v.width), @intFromFloat(v.height));
    gl.useProgram(g.sky);
    gl.bindVertexArray(g.sky_vao);
    g.vec3(g.sky_u.eye, v.eye);
    g.vec3(g.sky_u.right, v.right);
    g.vec3(g.sky_u.up, v.up);
    g.vec3(g.sky_u.back, v.back);
    g.vec3(g.sky_u.sun, sun);
    g.vec3(g.sky_u.glow, glow);
    g.vec3(g.sky_u.base, if (g.style == .night) .{ 0.01, 0.015, 0.04 } else .{ 0.02, 0.06, 0.13 });
    gl.uniform2f(g.sky_u.size, @floatCast(v.width), @floatCast(v.height));
    gl.uniform1f(g.sky_u.focal, @floatCast(v.focal));
    gl.drawArrays(GL.triangles, 0, 3);

    gl.useProgram(g.ground);
    gl.bindVertexArray(g.ground_vao);
    g.vec3(g.ground_u.eye, v.eye);
    g.vec3(g.ground_u.right, v.right);
    g.vec3(g.ground_u.up, v.up);
    g.vec3(g.ground_u.back, v.back);
    g.vec3(g.ground_u.sun, sun);
    g.vec3(g.ground_u.glow, glow);
    gl.uniform2f(g.ground_u.lens, @floatCast(2 * v.focal / v.width), @floatCast(2 * v.focal / v.height));
    gl.uniform1f(g.ground_u.shade, @floatCast(if (g.style == .night) 0.35 else geo.smooth(1500, 9000, km)));
    gl.uniform2f(g.ground_u.tone, if (g.style == .satellite) 1.18 else 1.05, if (g.style == .satellite) 1.12 else 1);

    var walk: Walk = .init(g, v, true);
    walk.visit(0, 0, 0);
    if (g.tiles.count() > max_tiles) g.evict();
}

fn vec3(g: *Globe, loc: Loc, v: Vec3) void {
    g.gl.uniform3f(loc, @floatCast(v[0]), @floatCast(v[1]), @floatCast(v[2]));
}

fn evict(g: *Globe) void {
    var old: std.ArrayList(Key) = .empty;
    defer old.deinit(g.gpa);
    var it = g.tiles.valueIterator();
    while (it.next()) |t| {
        // Coarse tiles stand in for finer ones that are still loading.
        if (t.*.state != .loading and t.*.key.z > 4 and t.*.used + 90 < g.frame) old.append(g.gpa, t.*.key) catch return;
    }
    for (old.items) |key| {
        const t = g.tiles.fetchRemove(key).?.value;
        if (t.state == .failed) g.failed -= 1;
        g.destroy(t);
    }
}

const Walk = struct {
    g: *Globe,
    v: View,
    drawing: bool,
    eye_dir: Vec3,
    horizon: f64,

    fn init(g: *Globe, v: View, drawing: bool) Walk {
        const far = geo.length(v.eye);
        return .{ .g = g, .v = v, .drawing = drawing, .eye_dir = geo.scale(v.eye, 1 / far), .horizon = std.math.acos(@min(1, 1 / far)) };
    }

    fn visit(w: *Walk, z: u8, x: u28, y: u28) void {
        const n: f64 = @floatFromInt(@as(u32, 1) << @intCast(z));
        const fx: f64 = @floatFromInt(x);
        const fy: f64 = @floatFromInt(y);
        const center = mercator((fx + 0.5) / n, (fy + 0.5) / n);
        var spread: f64 = 0;
        for ([_]f64{ 0, 1 }) |cx| for ([_]f64{ 0, 1 }) |cy| {
            spread = @max(spread, geo.angle(center, mercator((fx + cx) / n, (fy + cy) / n)));
        };
        if (z > 1) {
            if (geo.angle(w.eye_dir, center) - spread > w.horizon) return;
            if (w.outside(center, spread)) return;
        }

        const size = 2 * std.math.pi * @cos(geo.point(center).lat * std.math.pi / 180) / n;
        const near = @max(geo.length(center - w.v.eye) - spread, (geo.length(w.v.eye) - 1) * 0.9, 1e-5);
        const pixels = size / near * w.v.focal;
        if (z < 2 or (pixels > 256 * 1.6 and z < w.g.style.maxZoom())) {
            for (0..4) |i| w.visit(z + 1, x * 2 + @as(u28, @intCast(i & 1)), y * 2 + @as(u28, @intCast(i >> 1)));
            return;
        }
        w.leaf(.{ .z = z, .x = x, .y = y });
    }

    fn outside(w: Walk, center: Vec3, radius: f64) bool {
        const d = center - w.v.eye;
        const depth = -geo.dot(d, w.v.back);
        if (depth < -radius) return true;
        const tx = w.v.width / 2 / w.v.focal;
        const ty = w.v.height / 2 / w.v.focal;
        return @abs(geo.dot(d, w.v.right)) > depth * tx + radius * @sqrt(1 + tx * tx) or
            @abs(geo.dot(d, w.v.up)) > depth * ty + radius * @sqrt(1 + ty * ty);
    }

    fn leaf(w: *Walk, key: Key) void {
        const g = w.g;
        const tile = g.want(key) orelse return;
        g.missing += @intFromBool(tile.state != .ready and tile.state != .failed);
        if (!w.drawing) return;

        // Until it arrives, a crop of the closest ancestor stands in.
        var k = key;
        var crop: [3]f32 = .{ 0, 0, 1 };
        const texture = tile.texture orelse while (k.z > 0) {
            crop = .{
                (crop[0] + @as(f32, @floatFromInt(k.x & 1))) / 2,
                (crop[1] + @as(f32, @floatFromInt(k.y & 1))) / 2,
                crop[2] / 2,
            };
            k = .{ .z = k.z - 1, .x = k.x >> 1, .y = k.y >> 1 };
            const t = g.tiles.get(k) orelse continue;
            if (t.texture) |texture| {
                t.used = g.frame;
                break texture;
            }
        } else return;

        const gl = g.gl;
        const n: f64 = @floatFromInt(@as(u32, 1) << @intCast(key.z));
        gl.bindTexture(GL.texture_2d, texture);
        gl.uniform3f(g.ground_u.tile, @floatCast(@as(f64, @floatFromInt(key.x)) / n), @floatCast(@as(f64, @floatFromInt(key.y)) / n), @floatCast(1 / n));
        gl.uniform3f(g.ground_u.crop, crop[0], crop[1], crop[2]);
        gl.drawElements(GL.triangles, grid * grid * 6, GL.unsigned_short, 0);
    }
};

fn mercator(x: f64, y: f64) Vec3 {
    // The first and last rows reach the poles.
    const lat = if (y <= 0) 90 else if (y >= 1) -90 else (2 * std.math.atan(@exp(std.math.pi * (1 - 2 * y))) - std.math.pi / 2.0) * 180 / std.math.pi;
    return geo.vec(.{ .lat = lat, .lng = x * 360 - 180 });
}

/// The tile, on its way if it isn't here yet.
fn want(g: *Globe, key: Key) ?*Tile {
    const slot = g.tiles.getOrPut(g.gpa, key) catch return null;
    if (!slot.found_existing) {
        const t = g.gpa.create(Tile) catch {
            _ = g.tiles.remove(key);
            return null;
        };
        t.* = .{ .globe = g, .key = key };
        slot.value_ptr.* = t;
    }
    const t = slot.value_ptr.*;
    t.used = g.frame;
    if (t.state == .idle and g.loading < max_loading and web.window().performance().now() >= g.paused_until) g.load(t);
    return t;
}

fn load(g: *Globe, t: *Tile) void {
    const doc = web.document();
    defer doc.deinit();
    const image = doc.createElement("img", null).as(web.HtmlImageElement);
    image.setCrossOrigin("anonymous");
    t.on_load = .bind(t, loaded, .{});
    t.on_error = .bind(t, broken, .{});
    image.addEventListener("load", t.on_load, null);
    image.addEventListener("error", t.on_error, null);
    t.image = image;
    t.state = .loading;
    g.loading += 1;
    var buf: [256]u8 = undefined;
    image.setSrc(g.style.url(&buf, t.key));
}

fn finish(t: *Tile) void {
    t.globe.loading -= 1;
    t.on_load.release();
    t.on_error.release();
    if (t.image) |image| image.deinit();
    t.image = null;
}

fn loaded(t: *Tile, _: []const js.Value) void {
    const g = t.globe;
    if (!t.orphan) {
        const gl = g.gl;
        const texture = gl.createTexture();
        gl.bindTexture(GL.texture_2d, texture);
        gl.texImage2d6(GL.texture_2d, 0, GL.rgba, GL.rgba, GL.unsigned_byte, t.image.?);
        gl.generateMipmap(GL.texture_2d);
        gl.texParameteri(GL.texture_2d, GL.texture_min_filter, GL.linear_mipmap_linear);
        gl.texParameteri(GL.texture_2d, GL.texture_wrap_s, GL.clamp_to_edge);
        gl.texParameteri(GL.texture_2d, GL.texture_wrap_t, GL.clamp_to_edge);
        // TEXTURE_MAX_ANISOTROPY_EXT
        if (g.anisotropy > 0) gl.texParameterf(GL.texture_2d, 0x84FE, g.anisotropy);
        t.texture = texture;
        t.state = .ready;
        g.errors = 0;
    }
    finish(t);
    if (t.orphan) g.gpa.destroy(t);
    g.on_change();
}

fn broken(t: *Tile, _: []const js.Value) void {
    const g = t.globe;
    finish(t);
    if (t.orphan) return g.gpa.destroy(t);
    t.tries += 1;
    t.state = if (t.tries < max_tries) .idle else .failed;
    const now = web.window().performance().now();
    if (now >= g.paused_until) {
        g.errors += 1;
        g.paused_until = now + 1000 * @as(f64, @floatFromInt(@as(u32, 1) << @intCast(@min(g.errors, 4))));
    }
    if (t.state == .failed) g.failed += 1;
    g.on_change();
}

const sky_vertex =
    \\#version 300 es
    \\void main() {
    \\  vec2 p = vec2(float((gl_VertexID << 1) & 2), float(gl_VertexID & 2));
    \\  gl_Position = vec4(p * 2.0 - 1.0, 0.0, 1.0);
    \\}
;

const sky_fragment =
    \\#version 300 es
    \\precision highp float;
    \\uniform vec3 eye, right, up, back, sun, base, glow;
    \\uniform vec2 size;
    \\uniform float focal;
    \\out vec4 color;
    \\float hash(vec3 p) {
    \\  p = fract(p * vec3(0.1031, 0.1030, 0.0973));
    \\  p += dot(p, p.yzx + 33.33);
    \\  return fract((p.x + p.y) * p.z);
    \\}
    \\float stars(vec3 d, float scale, float rare) {
    \\  vec3 p = d * scale;
    \\  vec3 cell = floor(p);
    \\  float r = hash(cell);
    \\  if (r < rare) return 0.0;
    \\  vec3 at = vec3(hash(cell + 7.0), hash(cell + 13.0), hash(cell + 29.0)) * 0.5 + 0.25;
    \\  float bright = hash(cell + 41.0);
    \\  return smoothstep(0.24, 0.0, length(fract(p) - at)) * (0.25 + 0.75 * bright * bright);
    \\}
    \\void main() {
    \\  vec2 q = (gl_FragCoord.xy - size * 0.5) / focal;
    \\  vec3 d = normalize(right * q.x + up * q.y - back);
    \\  float along = -dot(eye, d);
    \\  vec3 near = eye + d * along;
    \\  float r = length(near);
    \\  if (along > 0.0 && r < 1.0) {
    \\    vec3 n = normalize(near - d * sqrt(1.0 - r * r));
    \\    float rim = pow(1.0 - clamp(dot(n, -d), 0.0, 1.0), 3.2);
    \\    color = vec4(mix(base, glow * mix(0.35, 1.0, smoothstep(-0.25, 0.65, dot(n, sun))), rim * 0.72), 1.0);
    \\    return;
    \\  }
    \\  vec3 c = vec3(0.006, 0.009, 0.02);
    \\  c += vec3(0.85, 0.92, 1.0) * (stars(d, 95.0, 0.986) + 0.6 * stars(d, 190.0, 0.985));
    \\  if (along > 0.0) {
    \\    float h = r - 1.0;
    \\    float lit = mix(0.22, 1.0, smoothstep(-0.35, 0.6, dot(near / r, sun)));
    \\    c = c * (1.0 - exp(-h * 40.0)) + glow * lit * (exp(-h * 55.0) * 0.95 + exp(-h * 13.0) * 0.28);
    \\  }
    \\  color = vec4(c, 1.0);
    \\}
;

const ground_vertex =
    \\#version 300 es
    \\precision highp float;
    \\layout(location = 0) in vec2 corner;
    \\uniform vec3 eye, right, up, back, tile, crop;
    \\uniform vec2 lens;
    \\out vec2 uv;
    \\out vec3 normal, ray;
    \\const float PI = 3.141592653589793;
    \\void main() {
    \\  vec2 m = tile.xy + corner * tile.z;
    \\  float lng = (m.x - 0.5) * 2.0 * PI;
    \\  float lat = 2.0 * atan(exp(PI * (1.0 - 2.0 * m.y))) - PI * 0.5;
    \\  if (m.y < 1e-6) lat = PI * 0.5;
    \\  if (m.y > 1.0 - 1e-6) lat = -PI * 0.5;
    \\  normal = vec3(cos(lat) * cos(lng), cos(lat) * sin(lng), sin(lat));
    \\  ray = normal - eye;
    \\  uv = crop.xy + corner * crop.z;
    \\  gl_Position = vec4(dot(ray, right) * lens.x, dot(ray, up) * lens.y, 0.0, -dot(ray, back));
    \\}
;

const ground_fragment =
    \\#version 300 es
    \\precision highp float;
    \\in vec2 uv;
    \\in vec3 normal, ray;
    \\uniform sampler2D image;
    \\uniform vec3 sun, glow;
    \\uniform vec2 tone;
    \\uniform float shade;
    \\out vec4 color;
    \\void main() {
    \\  vec3 c = texture(image, uv).rgb;
    \\  c = mix(vec3(dot(c, vec3(0.299, 0.587, 0.114))), c, tone.x);
    \\  c = clamp((c - 0.45) * tone.y + 0.47, 0.0, 1.0);
    \\  c = pow(c, vec3(mix(0.76, 1.0, shade)));
    \\  vec3 n = normalize(normal);
    \\  float day = smoothstep(-0.25, 0.65, dot(n, sun));
    \\  c *= mix(1.0, mix(0.1, 1.08, day), shade);
    \\  float rim = pow(1.0 - clamp(dot(n, -normalize(ray)), 0.0, 1.0), 3.2);
    \\  c = mix(c, glow * mix(0.35, 1.0, day), rim * 0.72);
    \\  color = vec4(c, 1.0);
    \\}
;
