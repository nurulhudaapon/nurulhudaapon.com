//! A modal that crops, rotates and adjusts an image before upload. WebGL2
//! renders the live preview, and the same shader renders the result.
const Tools = @This();

const std = @import("std");
const zx = @import("zx");
const geo = @import("image.zig");

const web = zx.client.web;
const js = zx.client.js;
const Gl = web.WebGL2RenderingContext;
const Allocator = std.mem.Allocator;

pub const Edit = struct {
    /// Quarter turns clockwise.
    rotate: u2 = 0,
    crop: geo.Rect = .full,
    /// Stops, -1 to 1.
    exposure: f32 = 0,
    /// -1 to 1.
    contrast: f32 = 0,
    /// 0 to 1.
    sharpen: f32 = 0,
};

pub const Options = struct {
    max_width: u32,
    /// 0–1; where the quality slider starts.
    quality: f64 = 0.85,
    /// The source's size in bytes, shown beside the estimate; 0 when unknown.
    original: u64 = 0,
    /// Encoded sizes of a candidate output, for the size preview.
    estimate: ?*const fn (ctx: ?*anyopaque, bitmap: web.ImageBitmap, quality: f64) ?Sizes = null,
};

pub const Sizes = struct {
    bytes: usize,
    label: []const u8,
    alternate: ?usize = null,
    alternate_label: []const u8 = "",
};

pub const Result = struct { bitmap: web.ImageBitmap, quality: f64 };

/// Gets the edited image (at most `max_width` wide), or null when cancelled.
pub const Done = *const fn (ctx: ?*anyopaque, result: ?Result) void;

gpa: Allocator,
dialog: web.HTMLDialogElement,
frame: web.HTMLElement,
view: web.ImageBitmapRenderingContext,
view_canvas: web.HTMLCanvasElement,
crop_el: web.HTMLElement,
size_el: web.HTMLElement,
estimate_el: web.HTMLElement,
quality_el: web.HTMLElement,
canvas: web.OffscreenCanvas,
gl: Gl,
program: web.WebGLProgram,
texture: web.WebGLTexture,
u: Uniforms,
source: web.ImageBitmap,
width: u32,
height: u32,
max_width: u32,
quality: f64,
original: u64,
estimate: ?*const fn (ctx: ?*anyopaque, bitmap: web.ImageBitmap, quality: f64) ?Sizes,
/// Bumped per estimate, so a slower, older one doesn't overwrite a newer one.
generation: u32 = 0,
/// Estimates still running; the dialog's memory is freed after the last one.
estimating: u32 = 0,
closed: bool = false,
edit: Edit = .{},
/// Width / height in pixels, when the crop is locked to one.
aspect: ?f64 = null,
drag: ?Drag = null,
busy: bool = false,
ctx: ?*anyopaque,
done: Done,
listeners: [9]js.Callback = undefined,

const Uniforms = struct { crop: web.WebGLUniformLocation, step: web.WebGLUniformLocation, rotate: web.WebGLUniformLocation, adjust: web.WebGLUniformLocation };

const Drag = struct { handle: ?geo.Corner, x: f64, y: f64, start: geo.Rect, pointer: i32 };

/// Largest side kept from the original; bigger photos are scaled down first.
const max_source = 4096;

const aspects = [_]struct { []const u8, []const u8, ?f64 }{
    .{ "free", "Free", null },
    .{ "16:9", "16:9", 16.0 / 9.0 },
    .{ "4:3", "4:3", 4.0 / 3.0 },
    .{ "1:1", "1:1", 1 },
};

const Act = enum { rotate, reset, cancel, apply, aspect };

/// Opens the dialog for an image `file` (a `Blob`); `done` runs once it closes.
pub fn open(gpa: Allocator, file: anytype, opts: Options, ctx: ?*anyopaque, done: Done) !void {
    const decoded: web.ImageBitmap = .{ .h = try js.awaitValue(web.window().createImageBitmap(file, .{ .premultiplyAlpha = "none" }).h) };
    defer decoded.deinit();

    const canvas: web.OffscreenCanvas = .new(1, 1);
    errdefer canvas.deinit();
    const ctx_value = canvas.getContext(.webgl2, .{ .premultipliedAlpha = true, .antialias = false, .depth = false });
    if (@backingInt(ctx_value) <= 1) return error.WebGl2Unavailable;
    const gl: Gl = .{ .h = ctx_value };
    errdefer gl.deinit();

    const limit: u32 = @min(max_source, @as(u32, @intFromFloat(gl.getParameter(Gl.MAX_TEXTURE_SIZE).float() catch 4096)));
    const size = geo.fitWithin(decoded.width(), decoded.height(), limit);
    const source: web.ImageBitmap = .{ .h = try js.awaitValue(web.window().createImageBitmap(decoded, .{
        .premultiplyAlpha = "none",
        .resizeWidth = size[0],
        .resizeHeight = size[1],
        .resizeQuality = "high",
    }).h) };
    errdefer source.deinit();

    const program = try compile(gpa, gl);
    gl.useProgram(program);
    const texture = gl.createTexture();
    gl.activeTexture(Gl.TEXTURE0);
    gl.bindTexture(Gl.TEXTURE_2D, texture);
    gl.texImage2D6(Gl.TEXTURE_2D, 0, Gl.RGBA, Gl.RGBA, Gl.UNSIGNED_BYTE, source);
    gl.generateMipmap(Gl.TEXTURE_2D);
    gl.texParameteri(Gl.TEXTURE_2D, Gl.TEXTURE_MIN_FILTER, Gl.LINEAR_MIPMAP_LINEAR);
    gl.texParameteri(Gl.TEXTURE_2D, Gl.TEXTURE_MAG_FILTER, Gl.LINEAR);
    gl.texParameteri(Gl.TEXTURE_2D, Gl.TEXTURE_WRAP_S, Gl.CLAMP_TO_EDGE);
    gl.texParameteri(Gl.TEXTURE_2D, Gl.TEXTURE_WRAP_T, Gl.CLAMP_TO_EDGE);

    const doc = web.document();
    defer doc.deinit();
    const dialog = doc.createElement("dialog", null).as(web.HTMLDialogElement);
    dialog.setClassName("ed-tools");
    dialog.setAttribute("aria-label", "Edit image");
    dialog.setInnerHTML(try markup(gpa, opts.quality));
    const body = doc.body() orelse return error.NoBody;
    defer body.deinit();
    _ = body.appendChild(dialog);

    const t = try gpa.create(Tools);
    t.* = .{
        .gpa = gpa,
        .dialog = dialog,
        .frame = query(dialog, ".ed-tools-frame"),
        .view_canvas = query(dialog, ".ed-tools-frame canvas").as(web.HTMLCanvasElement),
        .view = undefined,
        .crop_el = query(dialog, ".ed-tools-crop"),
        .size_el = query(dialog, ".ed-tools-size"),
        .estimate_el = query(dialog, ".ed-tools-estimate"),
        .quality_el = query(dialog, ".ed-tools-quality output"),
        .canvas = canvas,
        .gl = gl,
        .program = program,
        .texture = texture,
        .u = .{
            .crop = gl.getUniformLocation(program, "u_crop").?,
            .step = gl.getUniformLocation(program, "u_step").?,
            .rotate = gl.getUniformLocation(program, "u_rotate").?,
            .adjust = gl.getUniformLocation(program, "u_adjust").?,
        },
        .source = source,
        .width = size[0],
        .height = size[1],
        .max_width = opts.max_width,
        .quality = opts.quality,
        .original = opts.original,
        .estimate = opts.estimate,
        .ctx = ctx,
        .done = done,
    };
    t.view = .{ .h = t.view_canvas.getContext("bitmaprenderer", null) };

    const on = .{
        .{ dialog.as(web.EventTarget), "click", onClick },
        .{ dialog.as(web.EventTarget), "input", onInput },
        .{ dialog.as(web.EventTarget), "change", onChange },
        .{ dialog.as(web.EventTarget), "cancel", onCancel },
        .{ t.frame.as(web.EventTarget), "pointerdown", onPointerDown },
        .{ t.frame.as(web.EventTarget), "pointermove", onPointerMove },
        .{ t.frame.as(web.EventTarget), "pointerup", onPointerUp },
        .{ t.frame.as(web.EventTarget), "pointercancel", onPointerUp },
        .{ t.crop_el.as(web.EventTarget), "keydown", onCropKey },
    };
    inline for (on, 0..) |l, i| {
        t.listeners[i] = .bind(t, l[2], .{});
        l[0].addEventListener(l[1], t.listeners[i], null);
    }
    dialog.showModal();
    t.layout();
    t.sync();
    t.crop_el.focus(null);
    t.updateEstimate();
}

fn markup(gpa: Allocator, quality: f64) ![]const u8 {
    var w: std.Io.Writer.Allocating = .init(gpa);
    defer w.deinit();
    try w.writer.writeAll(
        \\<div class="ed-tools-stage"><div class="ed-tools-frame"><canvas aria-hidden="true"></canvas>
        \\<div class="ed-tools-crop" tabindex="0" role="group" aria-label="Crop area. Arrow keys move it; Shift with arrow keys resizes it.">
        \\<span data-corner="nw"></span><span data-corner="ne"></span><span data-corner="sw"></span><span data-corner="se"></span>
        \\</div></div></div>
        \\<div class="ed-tools-panel">
        \\<div class="ed-tools-group" role="group" aria-label="Crop shape"><span class="ed-tools-label">Crop</span><div class="ed-tools-row">
    );
    for (aspects) |a| try w.writer.print(
        "<button type=\"button\" data-act=\"aspect\" data-aspect=\"{s}\" aria-pressed=\"{}\" aria-label=\"Crop {s}\">{s}</button>",
        .{ a[0], a[2] == null, a[1], a[1] },
    );
    try w.writer.writeAll(
        \\</div></div>
        \\<div class="ed-tools-row"><button type="button" data-act="rotate" aria-label="Rotate 90 degrees clockwise">↻ Rotate</button>
        \\<button type="button" data-act="reset">Reset</button></div>
    );
    for ([_][3][]const u8{
        .{ "exposure", "Brightness", "min=\"-100\" max=\"100\"" },
        .{ "contrast", "Contrast", "min=\"-100\" max=\"100\"" },
        .{ "sharpen", "Sharpen", "min=\"0\" max=\"100\"" },
    }) |s| try w.writer.print(
        "<label class=\"ed-tools-slider\"><span class=\"ed-tools-label\">{s}</span><input type=\"range\" data-adjust=\"{s}\" {s} value=\"0\"></label>",
        .{ s[1], s[0], s[2] },
    );
    const percent: u32 = @intFromFloat(@round(quality * 100));
    try w.writer.print(
        "<label class=\"ed-tools-slider ed-tools-quality\"><span class=\"ed-tools-label\">Quality <output>{d}%</output></span><input type=\"range\" data-quality min=\"30\" max=\"100\" value=\"{d}\"></label>",
        .{ percent, percent },
    );
    try w.writer.writeAll(
        \\<p class="ed-tools-size" aria-live="polite"></p>
        \\<p class="ed-tools-estimate" aria-live="polite"></p>
        \\<div class="ed-tools-row ed-tools-actions"><button type="button" data-act="cancel">Cancel</button>
        \\<button type="button" data-act="apply" class="ed-tools-apply">Apply</button></div>
        \\</div>
    );
    return w.toOwnedSlice();
}

fn query(root: anytype, sel: []const u8) web.HTMLElement {
    return (root.querySelector(sel) orelse unreachable).as(web.HTMLElement);
}

fn finish(t: *Tools, result: ?web.ImageBitmap) void {
    const ctx = t.ctx;
    const done = t.done;
    const quality = t.quality;
    t.closed = true;
    t.dialog.close(null);
    t.dialog.remove();
    for (t.listeners) |l| l.release();
    if (t.estimating == 0) t.destroy();
    done(ctx, if (result) |bitmap| .{ .bitmap = bitmap, .quality = quality } else null);
}

fn destroy(t: *Tools) void {
    t.gl.deleteTexture(t.texture);
    t.gl.deleteProgram(t.program);
    inline for (.{ t.texture, t.program, t.gl, t.canvas, t.source, t.view, t.view_canvas, t.crop_el, t.size_el, t.estimate_el, t.quality_el, t.frame, t.dialog }) |h| h.deinit();
    t.gpa.destroy(t);
}

/// Encodes the current output in the background and shows how big it would be.
fn updateEstimate(t: *Tools) void {
    const estimate = t.estimate orelse return;
    t.generation +%= 1;
    const generation = t.generation;
    t.estimate_el.setTextContent("Estimating size…");
    const size = t.rotated();
    const out = geo.outputSize(size[0], size[1], t.edit.crop, t.max_width);
    const bitmap = t.render(t.edit.crop, out[0], out[1]);
    defer bitmap.deinit();

    t.estimating += 1;
    const sizes = estimate(t.ctx, bitmap, t.quality);
    t.estimating -= 1;
    if (t.closed) {
        if (t.estimating == 0) t.destroy();
        return;
    }
    if (generation != t.generation) return;

    var buf: [160]u8 = undefined;
    var w: std.Io.Writer = .fixed(&buf);
    const s = sizes orelse {
        t.estimate_el.setTextContent("Couldn't estimate the size.");
        return;
    };
    w.print("≈ {f} {s}", .{ bytes(s.bytes), s.label }) catch return;
    if (s.alternate) |alt| w.print(" · {f} {s}", .{ bytes(alt), s.alternate_label }) catch return;
    if (t.original > 0) w.print(" (original {f})", .{bytes(t.original)}) catch return;
    t.estimate_el.setTextContent(w.buffered());
}

fn bytes(n: u64) std.fmt.Alt(u64, formatBytes) {
    return .{ .data = n };
}

fn formatBytes(n: u64, w: *std.Io.Writer) std.Io.Writer.Error!void {
    const f: f64 = @floatFromInt(n);
    if (n >= 1024 * 1024) return w.print("{d:.1} MB", .{f / (1024 * 1024)});
    if (n >= 1024) return w.print("{d:.0} KB", .{f / 1024});
    return w.print("{d} B", .{n});
}

// --- Rendering --- //

const vertex_shader =
    \\#version 300 es
    \\uniform vec4 u_crop;
    \\out vec2 v_pos;
    \\void main() {
    \\  vec2 p = vec2(float(gl_VertexID & 1), float(gl_VertexID >> 1));
    \\  v_pos = u_crop.xy + p * u_crop.zw;
    \\  gl_Position = vec4(p.x * 2.0 - 1.0, 1.0 - p.y * 2.0, 0.0, 1.0);
    \\}
;

// `v_pos` is in the rotated image, (0, 0) top left; `u_adjust` is exposure, contrast, sharpen.
const fragment_shader =
    \\#version 300 es
    \\precision highp float;
    \\uniform sampler2D u_tex;
    \\uniform int u_rotate;
    \\uniform vec2 u_step;
    \\uniform vec3 u_adjust;
    \\in vec2 v_pos;
    \\out vec4 o;
    \\vec4 at(vec2 q) {
    \\  vec2 uv = u_rotate == 1 ? vec2(q.y, 1.0 - q.x) : u_rotate == 2 ? 1.0 - q : u_rotate == 3 ? vec2(1.0 - q.y, q.x) : q;
    \\  return texture(u_tex, uv);
    \\}
    \\void main() {
    \\  vec4 c = at(v_pos);
    \\  if (u_adjust.z > 0.0) {
    \\    vec3 blur = (at(v_pos + vec2(u_step.x, 0.0)).rgb + at(v_pos - vec2(u_step.x, 0.0)).rgb
    \\      + at(v_pos + vec2(0.0, u_step.y)).rgb + at(v_pos - vec2(0.0, u_step.y)).rgb) * 0.25;
    \\    c.rgb += (c.rgb - blur) * u_adjust.z * 2.0;
    \\  }
    \\  vec3 lin = pow(clamp(c.rgb, 0.0, 1.0), vec3(2.2)) * exp2(u_adjust.x);
    \\  vec3 rgb = pow(lin, vec3(1.0 / 2.2));
    \\  rgb = clamp((rgb - 0.5) * (1.0 + u_adjust.y) + 0.5, 0.0, 1.0);
    \\  o = vec4(rgb * c.a, c.a);
    \\}
;

fn compile(gpa: Allocator, gl: Gl) !web.WebGLProgram {
    const program = gl.createProgram();
    inline for (.{ .{ Gl.VERTEX_SHADER, vertex_shader }, .{ Gl.FRAGMENT_SHADER, fragment_shader } }) |s| {
        const shader = gl.createShader(s[0]) orelse return error.ShaderFailed;
        defer shader.deinit();
        gl.shaderSource(shader, s[1]);
        gl.compileShader(shader);
        if (!(gl.getShaderParameter(shader, Gl.COMPILE_STATUS).boolean() catch false)) {
            const log = gl.getShaderInfoLog(gpa, shader) catch null;
            defer if (log) |l| gpa.free(l);
            std.log.err("image tools: shader: {s}", .{log orelse ""});
            return error.ShaderFailed;
        }
        gl.attachShader(program, shader);
        gl.deleteShader(shader);
    }
    gl.linkProgram(program);
    if (!(gl.getProgramParameter(program, Gl.LINK_STATUS).boolean() catch false)) return error.ShaderFailed;
    return program;
}

/// Size of the rotated image.
fn rotated(t: *const Tools) [2]u32 {
    return if (t.edit.rotate % 2 == 1) .{ t.height, t.width } else .{ t.width, t.height };
}

/// Renders `crop` of the edited image at `w` × `h`.
fn render(t: *Tools, crop: geo.Rect, w: u32, h: u32) web.ImageBitmap {
    const gl = t.gl;
    t.canvas.setWidth(@floatFromInt(w));
    t.canvas.setHeight(@floatFromInt(h));
    gl.viewport(0, 0, @intCast(w), @intCast(h));
    gl.uniform4f(t.u.crop, @floatCast(crop.x), @floatCast(crop.y), @floatCast(crop.w), @floatCast(crop.h));
    gl.uniform2f(t.u.step, @floatCast(crop.w / @as(f64, @floatFromInt(w))), @floatCast(crop.h / @as(f64, @floatFromInt(h))));
    gl.uniform1i(t.u.rotate, t.edit.rotate);
    gl.uniform3f(t.u.adjust, t.edit.exposure, t.edit.contrast, t.edit.sharpen);
    gl.drawArrays(Gl.TRIANGLE_STRIP, 0, 4);
    return t.canvas.transferToImageBitmap();
}

/// Sizes the preview to fit the stage.
fn layout(t: *Tools) void {
    const stage = t.frame.parentElement() orelse return;
    defer stage.deinit();
    const gap = 24;
    const box_w: f64 = @floatFromInt(@max(stage.clientWidth() - 2 * gap, 100));
    const box_h: f64 = @floatFromInt(@max(stage.clientHeight() - 2 * gap, 100));
    const size = t.rotated();
    const iw: f64 = @floatFromInt(size[0]);
    const ih: f64 = @floatFromInt(size[1]);
    const scale = @min(box_w / iw, box_h / ih, 1);
    const style = t.frame.style();
    defer style.deinit();
    var buf: [32]u8 = undefined;
    style.setProperty("width", std.fmt.bufPrint(&buf, "{d}px", .{@floor(iw * scale)}) catch return, null);
    style.setProperty("height", std.fmt.bufPrint(&buf, "{d}px", .{@floor(ih * scale)}) catch return, null);
    const dpr = web.window().devicePixelRatio();
    t.view_canvas.setWidth(@intFromFloat(@max(1, @floor(iw * scale * dpr))));
    t.view_canvas.setHeight(@intFromFloat(@max(1, @floor(ih * scale * dpr))));
}

/// Redraws the preview and places the crop box.
fn sync(t: *Tools) void {
    const bitmap = t.render(.full, t.view_canvas.width(), t.view_canvas.height());
    t.view.transferFromImageBitmap(bitmap);
    bitmap.deinit();

    const c = t.edit.crop;
    const style = t.crop_el.style();
    defer style.deinit();
    var buf: [32]u8 = undefined;
    inline for (.{ .{ "left", c.x }, .{ "top", c.y }, .{ "width", c.w }, .{ "height", c.h } }) |p| {
        style.setProperty(p[0], std.fmt.bufPrint(&buf, "{d}%", .{p[1] * 100}) catch return, null);
    }
    const size = t.rotated();
    const out = geo.outputSize(size[0], size[1], c, t.max_width);
    t.size_el.setTextContent(std.fmt.bufPrint(&buf, "{d} × {d} px", .{ out[0], out[1] }) catch return);
}

fn setAspect(t: *Tools, aspect: ?f64) void {
    t.aspect = aspect;
    const size = t.rotated();
    t.edit.crop = geo.Rect.fit(aspect, @floatFromInt(size[0]), @floatFromInt(size[1]));
}

/// Width / height of the crop in normalized units, when locked.
fn ratio(t: *const Tools) ?f64 {
    const a = t.aspect orelse return null;
    const size = t.rotated();
    return a * @as(f64, @floatFromInt(size[1])) / @as(f64, @floatFromInt(size[0]));
}

// --- Events --- //

fn onClick(t: *Tools, args: []const js.Value) void {
    if (t.busy) return;
    const ev: web.Event = .{ .h = args[0] };
    const target = ev.target() orelse return;
    defer target.deinit();
    const button = target.as(web.Element).closest("[data-act]") orelse return;
    defer button.deinit();
    var buf: [16]u8 = undefined;
    var fba: std.heap.FixedBufferAllocator = .init(&buf);
    const name = (button.getAttribute(fba.allocator(), "data-act") catch return) orelse return;
    switch (std.meta.stringToEnum(Act, name) orelse return) {
        .cancel => return t.finish(null),
        .apply => return t.apply(),
        .rotate => {
            t.edit.rotate +%= 1;
            t.setAspect(t.aspect);
            t.layout();
        },
        .reset => {
            t.edit = .{};
            t.setAspect(null);
            t.resetControls();
            t.layout();
        },
        .aspect => {
            fba.reset();
            const value = (button.getAttribute(fba.allocator(), "data-aspect") catch return) orelse return;
            for (aspects) |a| if (std.mem.eql(u8, a[0], value)) t.setAspect(a[2]);
            t.markAspect(value);
        },
    }
    t.sync();
    t.updateEstimate();
}

/// A slider was released.
fn onChange(t: *Tools, _: []const js.Value) void {
    if (!t.busy) t.updateEstimate();
}

fn markAspect(t: *Tools, value: []const u8) void {
    const buttons = t.dialog.querySelectorAll("[data-aspect]");
    defer buttons.deinit();
    for (0..buttons.length()) |i| {
        const b = buttons.item(@intCast(i)) orelse continue;
        defer b.deinit();
        var buf: [16]u8 = undefined;
        var fba: std.heap.FixedBufferAllocator = .init(&buf);
        const v = (b.as(web.Element).getAttribute(fba.allocator(), "data-aspect") catch null) orelse "";
        b.as(web.Element).setAttribute("aria-pressed", if (std.mem.eql(u8, v, value)) "true" else "false");
    }
}

fn resetControls(t: *Tools) void {
    t.markAspect("free");
    const sliders = t.dialog.querySelectorAll("input[data-adjust]");
    defer sliders.deinit();
    for (0..sliders.length()) |i| {
        const s = sliders.item(@intCast(i)) orelse continue;
        defer s.deinit();
        s.as(web.HTMLInputElement).setValue("0");
    }
}

fn onInput(t: *Tools, args: []const js.Value) void {
    const ev: web.Event = .{ .h = args[0] };
    const target = ev.target() orelse return;
    defer target.deinit();
    const input = target.as(web.HTMLInputElement);
    var buf: [32]u8 = undefined;
    if (input.as(web.Element).hasAttribute("data-quality")) {
        t.quality = input.valueAsNumber() / 100;
        return t.quality_el.setTextContent(std.fmt.bufPrint(&buf, "{d}%", .{@as(u32, @intFromFloat(input.valueAsNumber()))}) catch return);
    }
    var fba: std.heap.FixedBufferAllocator = .init(&buf);
    const which = (input.as(web.Element).getAttribute(fba.allocator(), "data-adjust") catch return) orelse return;
    const v: f32 = @floatCast(input.valueAsNumber() / 100);
    if (std.mem.eql(u8, which, "exposure")) t.edit.exposure = v;
    if (std.mem.eql(u8, which, "contrast")) t.edit.contrast = v;
    if (std.mem.eql(u8, which, "sharpen")) t.edit.sharpen = v;
    t.sync();
}

fn onCancel(t: *Tools, args: []const js.Value) void {
    const ev: web.Event = .{ .h = args[0] };
    ev.preventDefault();
    if (!t.busy) t.finish(null);
}

fn apply(t: *Tools) void {
    t.busy = true;
    const size = t.rotated();
    const out = geo.outputSize(size[0], size[1], t.edit.crop, t.max_width);
    t.finish(t.render(t.edit.crop, out[0], out[1]));
}

fn onPointerDown(t: *Tools, args: []const js.Value) void {
    const ev: web.PointerEvent = .{ .h = args[0] };
    const target = ev.target() orelse return;
    defer target.deinit();
    const el = target.as(web.Element);
    const crop = el.closest(".ed-tools-crop") orelse return;
    crop.deinit();
    ev.preventDefault();
    var buf: [8]u8 = undefined;
    var fba: std.heap.FixedBufferAllocator = .init(&buf);
    const corner = (el.getAttribute(fba.allocator(), "data-corner") catch null) orelse "";
    t.drag = .{
        .handle = std.meta.stringToEnum(geo.Corner, corner),
        .x = ev.clientX(),
        .y = ev.clientY(),
        .start = t.edit.crop,
        .pointer = ev.pointerId(),
    };
    t.frame.setPointerCapture(ev.pointerId());
    t.crop_el.focus(null);
}

fn onPointerMove(t: *Tools, args: []const js.Value) void {
    const d = t.drag orelse return;
    const ev: web.PointerEvent = .{ .h = args[0] };
    const w: f64 = @floatFromInt(@max(t.frame.clientWidth(), 1));
    const h: f64 = @floatFromInt(@max(t.frame.clientHeight(), 1));
    const dx = (ev.clientX() - d.x) / w;
    const dy = (ev.clientY() - d.y) / h;
    t.edit.crop = if (d.handle) |c| d.start.resized(c, dx, dy, t.ratio()) else d.start.moved(dx, dy);
    t.sync();
}

fn onPointerUp(t: *Tools, _: []const js.Value) void {
    const d = t.drag orelse return;
    t.frame.releasePointerCapture(d.pointer);
    t.drag = null;
    t.updateEstimate();
}

fn onCropKey(t: *Tools, args: []const js.Value) void {
    const ev: web.KeyboardEvent = .{ .h = args[0] };
    var buf: [16]u8 = undefined;
    var fba: std.heap.FixedBufferAllocator = .init(&buf);
    const key = ev.key(fba.allocator()) catch return;
    const step = 0.01;
    const dx: f64 = if (std.mem.eql(u8, key, "ArrowLeft")) -step else if (std.mem.eql(u8, key, "ArrowRight")) step else 0;
    const dy: f64 = if (std.mem.eql(u8, key, "ArrowUp")) -step else if (std.mem.eql(u8, key, "ArrowDown")) step else 0;
    if (dx == 0 and dy == 0) return;
    ev.preventDefault();
    const c = t.edit.crop;
    t.edit.crop = if (ev.shiftKey()) c.resized(.se, dx, dy, t.ratio()) else c.moved(dx, dy);
    t.sync();
}
