// Plays the film in the page's canvas and exports it: every frame waits for its map tiles,
// goes through WebCodecs as H.264 and lands in an MP4.
const std = @import("std");
const zx = @import("zx");
const mp4 = @import("../../../../travel/mp4.zig");
const sound = @import("../../../../travel/sound.zig");
const Stop = @import("../../../../travel/Stop.zig");
const period = @import("../../../../travel/period.zig");
const day = @import("../../../../travel/day.zig");
const Film = @import("../../../../travel/Film.zig");
const View = @import("View.zig");
const Globe = @import("Globe.zig");
const Borders = @import("Borders.zig");
const overlay = @import("overlay.zig");
const player = @import("player.zig");
pub const Photos = @import("Photos.zig");

const web = zx.client.web;
const js = zx.client.js;
const gpa = zx.allocator;

pub const Style = Globe.Style;
pub const Sound = sound.Style;

pub const Shape = enum {
    wide,
    tall,
    square,

    pub fn label(s: Shape) []const u8 {
        return switch (s) {
            .wide => "16:9",
            .tall => "9:16",
            .square => "1:1",
        };
    }
};

pub const Quality = enum {
    hd,
    qhd,
    uhd,

    pub fn label(q: Quality) []const u8 {
        return switch (q) {
            .hd => "1080p",
            .qhd => "1440p",
            .uhd => "4K",
        };
    }

    fn short(q: Quality) u32 {
        return switch (q) {
            .hd => 1080,
            .qhd => 1440,
            .uhd => 2160,
        };
    }
};

pub const Settings = struct {
    period: []const u8 = "all",
    style: Style = .satellite,
    shape: Shape = .wide,
    quality: Quality = .hd,
    fps: u32 = 30,
    /// 0 for a natural pace.
    seconds: u32 = 0,
    title: []const u8 = "",
    stats: bool = true,
    sound: Sound = .calm,

    fn size(s: Settings, short: u32) [2]u32 {
        const long = short * 16 / 9;
        return switch (s.shape) {
            .wide => .{ long, short },
            .tall => .{ short, long },
            .square => .{ short, short },
        };
    }
};

pub const Status = struct {
    phase: enum { loading, empty, ready, exporting, done, failed } = .loading,
    playing: bool = false,
    percent: u32 = 0,
    message: []const u8 = "",
    /// The finished file.
    url: []const u8 = "",
    name: []const u8 = "",
    megabytes: f64 = 0,
};

var canvas: ?web.HtmlCanvasElement = null;
var c2d: ?web.CanvasRenderingContext2d = null;
var globe: ?*Globe = null;
var borders: Borders = .{ .gpa = gpa, .data = "" };
var photos: Photos = .{ .gpa = gpa, .on_change = photoChanged };

var stops: []const Stop = &.{};
var settings: Settings = .{};
var film: ?Film = null;
var film_arena: std.heap.ArenaAllocator = .init(gpa);
var frame_arena: std.heap.ArenaAllocator = .init(gpa);
var text: overlay.Text = .{ .title = "", .subtitle = "", .credit = "", .stats = true };

var status: Status = .{};
var on_status: ?*const fn (Status) void = null;

var time: f64 = 0;
var last_tick: f64 = 0;
var raf: u32 = 0;
var retrying = false;
var job: ?*Job = null;

/// Draws into `el` until `detach`; `listener` hears about playback and exports.
pub fn attach(el: web.HtmlCanvasElement, listener: *const fn (Status) void) void {
    detach();
    canvas = el;
    on_status = listener;
    c2d = web.context2d(el);
    if (globe == null) globe = Globe.create(gpa, tileChanged) catch {
        return report(.{ .phase = .failed, .message = "This browser can't draw the globe: WebGL2 is unavailable." });
    };
    schedule();
}

pub fn detach() void {
    cancel();
    player.stop();
    if (raf != 0) web.window().cancelAnimationFrame(raf);
    raf = 0;
    status.playing = false;
    if (canvas) |el| el.deinit();
    if (c2d) |c| c.deinit();
    canvas = null;
    c2d = null;
    on_status = null;
}

pub fn attached() bool {
    return canvas != null;
}

pub fn setBorders(data: []const u8) void {
    borders.data = data;
    schedule();
}

/// Rebuilds the film from copies of its inputs.
pub fn configure(new_stops: []const Stop, s: Settings) void {
    if (job != null) return;
    player.stop();
    film = null;
    _ = film_arena.reset(.retain_capacity);
    const a = film_arena.allocator();
    copy(a, new_stops, s) catch return;
    build(a) catch |err| {
        std.log.err("travel: {t}", .{err});
    };
    if (globe) |g| g.setStyle(s.style);
    const f = film orelse {
        status.playing = false;
        report(.{ .phase = .empty });
        return schedule();
    };
    photos.load(f);
    time = @min(time, f.duration);
    report(.{ .phase = .ready, .playing = status.playing });
    showTime();
    schedule();
}

fn copy(a: std.mem.Allocator, from: []const Stop, s: Settings) !void {
    const own = try a.dupe(Stop, from);
    for (own) |*stop| {
        stop.place = try a.dupe(u8, stop.place);
        stop.country = try a.dupe(u8, stop.country);
        stop.route = try a.dupe(u8, stop.route);
        stop.photos = try a.dupe(Stop.Photo, stop.photos);
    }
    stops = own;
    settings = s;
    settings.period = try a.dupe(u8, s.period);
    settings.title = try a.dupe(u8, s.title);
}

fn build(a: std.mem.Allocator) !void {
    const span: period.Period = .parse(settings.period);
    const chosen = try period.select(a, stops, span);
    const f = try Film.direct(a, chosen, .{ .seconds = @floatFromInt(settings.seconds), .stop_km = settings.style.stopKm() }) orelse return;
    text = .{
        .title = if (settings.title.len > 0) settings.title else try period.title(a, stops, span),
        .subtitle = day.range(a, f.nodes[0].arrived, f.nodes[f.nodes.len - 1].left),
        .credit = settings.style.credit(),
        .stats = settings.stats,
    };
    film = f;
}

pub fn toggle() void {
    const f = film orelse return;
    if (job != null) return;
    status.playing = !status.playing;
    if (status.playing and time >= f.duration - 0.05) time = 0;
    last_tick = web.window().performance().now();
    report(status);
    schedule();
}

/// `at` from 0 to 1.
pub fn seek(at: f64) void {
    const f = film orelse return;
    if (job != null) return;
    player.stop();
    time = std.math.clamp(at, 0, 1) * f.duration;
    showTime();
    schedule();
}

/// Shows the arrival at a stop.
pub fn show(stop: Stop) void {
    const f = film orelse return;
    if (job != null) return;
    for (f.nodes) |n| if (n.arrived >= stop.arrived - std.time.s_per_day and std.mem.eql(u8, n.place, stop.place)) {
        player.stop();
        time = n.t0 + (n.t1 - n.t0) * 0.5;
        status.playing = false;
        report(status);
        showTime();
        return schedule();
    };
}

fn report(next: Status) void {
    status = next;
    if (on_status) |f| f(status);
}

fn tileChanged() void {
    if (job) |j| return j.wake();
    schedule();
    const g = globe orelse return;
    if (!g.waiting() or retrying) return;
    retrying = true;
    _ = web.window().setTimeout(js.Callback.fromFn(retry, .{ .once = true }), 2000, .{});
}

fn photoChanged() void {
    if (job) |j| j.wake() else schedule();
}

fn retry(_: []const js.Value) void {
    retrying = false;
    tileChanged();
}

fn schedule() void {
    if (raf != 0 or canvas == null or job != null) return;
    raf = web.window().requestAnimationFrame(.fromFn(tick, .{ .once = true }));
}

fn tick(args: []const js.Value) void {
    raf = 0;
    const el = canvas orelse return;
    if (!el.isConnected()) return detach();
    const now = if (args.len > 0) args[0].float() catch 0 else 0;
    const f = film orelse return clear(el);
    if (status.playing) {
        // Out of sight, the sound ran on without the picture.
        if (now - last_tick > 1000) player.stop();
        const step = std.math.clamp((now - last_tick) / 1000, 0, 0.1);
        time = if (player.clock()) |heard| @max(time, heard) else time + step;
        last_tick = now;
        if (time >= f.duration) {
            time = f.duration;
            status.playing = false;
            report(status);
        }
        showTime();
    }
    if (status.playing and settings.sound != .off) player.keep(f, time, settings.sound) else player.stop();
    const rect = el.getBoundingClientRect();
    defer rect.deinit();
    const dpr = @min(2, web.window().devicePixelRatio());
    const short: u32 = @intFromFloat(std.math.clamp(@min(rect.width(), rect.height()) * dpr, 360, 1080));
    const size = settings.size(short & ~@as(u32, 1));
    draw(f, time, size);
    if (status.playing) {
        _ = globe.?.prepare(.init(f.moment(time + 1.2).camera, size[0], size[1]));
        schedule();
    }
}

fn clear(el: web.HtmlCanvasElement) void {
    if (c2d) |c| c.clearRect(0, 0, @floatFromInt(el.width()), @floatFromInt(el.height()));
}

fn draw(f: Film, at: f64, size: [2]u32) void {
    const el = canvas orelse return;
    const c = c2d orelse return;
    const g = globe orelse return;
    if (el.width() != size[0] or el.height() != size[1]) {
        el.setWidth(size[0]);
        el.setHeight(size[1]);
    }
    g.resize(size[0], size[1]);
    const m = f.moment(at);
    const v: View = .init(m.camera, size[0], size[1]);
    g.draw(v);
    c.drawImage(g.canvas, 0, 0);
    _ = frame_arena.reset(.retain_capacity);
    overlay.draw(frame_arena.allocator(), c, v, f, m, &borders, &photos, text);
}

// Written straight to the page: rendering the component every frame would be wasteful.
fn showTime() void {
    const f = film orelse return;
    const doc = web.document();
    defer doc.deinit();
    if (doc.getElementById("tv-seek")) |el| {
        defer el.deinit();
        var buf: [16]u8 = undefined;
        el.as(web.HtmlInputElement).setValue(std.fmt.bufPrint(&buf, "{d}", .{@as(u32, @intFromFloat(time / f.duration * 1000))}) catch return);
    }
    if (doc.getElementById("tv-time")) |el| {
        defer el.deinit();
        const t: u32 = @intFromFloat(time);
        const d: u32 = @intFromFloat(@round(f.duration));
        var buf: [32]u8 = undefined;
        el.setTextContent(std.fmt.bufPrint(&buf, "{d}:{d:0>2} / {d}:{d:0>2}", .{ t / 60, t % 60, d / 60, d % 60 }) catch return);
    }
}

// --- Export --- //

const Job = struct {
    film: Film,
    size: [2]u32,
    fps: u32,
    total: u32,
    next: u32 = 0,
    encoder: web.VideoEncoder,
    audio: ?*Audio = null,
    channel: web.MessageChannel,
    port: web.MessagePort,
    on_message: js.Callback,
    on_output: js.Callback,
    on_error: js.Callback,
    samples: std.ArrayList(mp4.Sample) = .empty,
    runs: std.ArrayList(mp4.Run) = .empty,
    avcc: []const u8 = "",
    /// Encoded chunks as `Uint8Array`s, moved into blobs as they add up.
    pending: std.ArrayList(js.Value) = .empty,
    pending_bytes: usize = 0,
    blobs: std.ArrayList(js.Value) = .empty,
    queued: bool = false,
    timer: bool = false,
    flushing: bool = false,
    over: bool = false,
    percent: u32 = 0,
    told_waiting: bool = false,

    // A message rather than a timer: background tabs throttle timers to one a second.
    fn wake(j: *Job) void {
        if (j.queued or j.over) return;
        j.queued = true;
        const port = j.channel.port2();
        defer port.deinit();
        port.postMessage(null, .{});
    }

    fn onMessage(j: *Job, _: []const js.Value) void {
        j.queued = false;
        if (j.over or j.flushing) return;
        j.step() catch |err| {
            std.log.err("travel: export: {t}", .{err});
            abort(j, "The export stopped unexpectedly. Try a lower quality.");
        };
    }

    fn step(j: *Job) !void {
        if (j.next == j.total) {
            j.flushing = true;
            const a = j.audio orelse return j.flushVideo();
            try a.fill(j.length());
            const p = a.encoder.flush();
            defer p.deinit();
            p.then(.fromFn(soundFlushed, .{ .once = true }), .fromFn(flushFailed, .{ .once = true }));
            return;
        }
        // Each output wakes the job again.
        if (j.encoder.encodeQueueSize() > 6) return;

        const g = globe orelse return error.NoWebGl;
        const at = @as(f64, @floatFromInt(j.next)) / @as(f64, @floatFromInt(j.fps));
        if (photos.waiting(j.film)) return j.poll();
        if (j.audio) |a| try a.fill(@min(at + 0.3, j.length()));
        const v: View = .init(j.film.moment(at).camera, j.size[0], j.size[1]);
        if (g.prepare(v) > 0) {
            if (g.waiting() and !j.told_waiting) {
                j.told_waiting = true;
                report(.{ .phase = .exporting, .percent = j.percent, .message = "The map server asked to slow down. Continuing shortly…" });
            }
            return j.poll();
        }

        draw(j.film, at, j.size);
        for ([_]f64{ 1, 2, 3.5 }) |ahead| _ = g.prepare(.init(j.film.moment(at + ahead).camera, j.size[0], j.size[1]));

        const micros = 1_000_000 / @as(f64, @floatFromInt(j.fps));
        const frame = web.VideoFrame.new(canvas orelse return error.Detached, .{
            .timestamp = @round(@as(f64, @floatFromInt(j.next)) * micros),
            .duration = @round(micros),
        });
        defer frame.deinit();
        j.encoder.encode(frame, .{ .keyFrame = j.next % (j.fps * 2) == 0 });
        frame.close();
        j.next += 1;

        const percent = j.next * 100 / j.total;
        if (percent != j.percent or j.told_waiting) {
            j.told_waiting = false;
            j.percent = percent;
            time = at;
            showTime();
            report(.{ .phase = .exporting, .percent = percent });
        }
        j.wake();
    }

    /// Tiles usually wake the job; this covers retries.
    fn poll(j: *Job) void {
        if (j.timer) return;
        j.timer = true;
        _ = web.window().setTimeout(js.Callback.fromFn(polled, .{ .once = true }), 250, .{});
    }

    fn length(j: *const Job) f64 {
        return @as(f64, @floatFromInt(j.total)) / @as(f64, @floatFromInt(j.fps));
    }

    fn flushVideo(j: *Job) void {
        const p = j.encoder.flush();
        defer p.deinit();
        p.then(.fromFn(flushed, .{ .once = true }), .fromFn(flushFailed, .{ .once = true }));
    }

    fn output(j: *Job, args: []const js.Value) void {
        if (j.over or args.len == 0) return;
        const chunk: web.EncodedVideoChunk = .{ .h = args[0] };
        j.keep(chunk, if (args.len > 1) args[1] else .undefined) catch return abort(j, "The browser ran out of memory.");
        j.wake();
    }

    fn keep(j: *Job, chunk: web.EncodedVideoChunk, metadata: js.Value) !void {
        if (j.avcc.len == 0 and @backingInt(metadata) > 1) {
            const config = try metadata.get("decoderConfig");
            defer config.deinit();
            if (@backingInt(config) > 1) {
                const description = try config.get("description");
                defer description.deinit();
                j.avcc = try description.bytesAlloc(gpa);
            }
        }
        try j.samples.append(gpa, .{
            .size = chunk.byteLength(),
            .key = chunk.type() == .key,
            .frame = @intFromFloat(@round(chunk.timestamp() * @as(f64, @floatFromInt(j.fps)) / 1_000_000)),
        });
        try j.take(chunk.object(), chunk.byteLength(), false);
    }

    fn take(j: *Job, chunk: js.Object, size: u32, audio: bool) !void {
        // The typed `copyTo` fills a copy, not the slice it's given.
        const array = try js.global.get(js.Object, "Uint8Array");
        defer array.deinit();
        const bytes = try array.new(.{size});
        errdefer bytes.deinit();
        try chunk.call(void, "copyTo", .{bytes});
        try j.pending.append(gpa, bytes.value);
        j.pending_bytes += size;
        const runs = j.runs.items;
        if (runs.len > 0 and runs[runs.len - 1].audio == audio) runs[runs.len - 1].count += 1 else try j.runs.append(gpa, .{ .audio = audio, .count = 1 });
        if (j.pending_bytes > 8 << 20) try j.spill();
    }

    fn spill(j: *Job) !void {
        if (j.pending.items.len == 0) return;
        try j.blobs.append(gpa, web.Blob.new(@as([]const js.Value, j.pending.items), null).h);
        for (j.pending.items) |bytes| bytes.deinit();
        j.pending.clearRetainingCapacity();
        j.pending_bytes = 0;
    }

    fn finish(j: *Job) !void {
        if (j.samples.items.len != j.total or j.avcc.len == 0) return error.Incomplete;
        try j.spill();
        const head = try mp4.head(gpa, .{
            .video = .{
                .width = @intCast(j.size[0]),
                .height = @intCast(j.size[1]),
                .fps = j.fps,
                .avcc = j.avcc,
                .samples = j.samples.items,
            },
            .audio = if (j.audio) |a| try a.track() else null,
            .runs = j.runs.items,
        });
        defer gpa.free(head);
        const first: js.Value = .init(js.bytes(head));
        try j.blobs.insert(gpa, 0, first);
        const file = web.Blob.new(@as([]const js.Value, j.blobs.items), .{ .type = @as([]const u8, "video/mp4") });
        defer file.deinit();
        if (status.url.len > 0) web.Url.revokeObjectUrl(status.url);
        const url = try web.Url.createObjectUrl(gpa, file);
        const name = try fileName();
        const missed = if (globe) |g| g.failed else 0;
        const megabytes = file.size() / 1_000_000;
        const silent = settings.sound != .off and j.audio == null;
        end(j);
        report(.{
            .phase = .done,
            .percent = 100,
            .url = url,
            .name = name,
            .megabytes = megabytes,
            .message = if (missed > 0) "Some map tiles couldn't be loaded, so parts may look blurry." else if (silent) "This browser can't add sound to a video, so it's silent." else "",
        });
        save(url, name);
    }

    fn end(j: *Job) void {
        j.over = true;
        job = null;
        if (j.encoder.state() != .closed) j.encoder.close();
        j.port.close();
        j.on_message.release();
        j.on_output.release();
        j.on_error.release();
        j.port.deinit();
        j.channel.deinit();
        j.encoder.deinit();
        for (j.blobs.items) |b| b.deinit();
        j.blobs.deinit(gpa);
        for (j.pending.items) |bytes| bytes.deinit();
        j.pending.deinit(gpa);
        j.samples.deinit(gpa);
        j.runs.deinit(gpa);
        if (j.audio) |a| a.end();
        gpa.free(j.avcc);
        gpa.destroy(j);
    }
};

/// The job's sound track, encoded a little ahead of the picture.
const Audio = struct {
    job: *Job,
    codec: @FieldType(mp4.Audio, "codec"),
    encoder: web.AudioEncoder,
    synth: sound.Synth,
    on_output: js.Callback,
    on_error: js.Callback,
    config: []const u8 = "",
    packet: u32 = 0,
    sizes: std.ArrayList(u32) = .empty,

    const chunk = 4800;

    const Config = struct { codec: []const u8, sampleRate: u32 = sound.rate, numberOfChannels: u32 = 2, bitrate: u32 = 192_000 };

    fn supported() ?Config {
        const known = js.global.get(js.Object, "AudioEncoder") catch return null;
        known.deinit();
        for ([_][]const u8{ "mp4a.40.2", "opus" }) |name| {
            const config: Config = .{ .codec = name };
            const answer = js.awaitValue(web.AudioEncoder.isConfigSupported(config).h) catch continue;
            defer answer.deinit();
            if ((js.Object{ .value = answer }).get(bool, "supported") catch false) return config;
        }
        return null;
    }

    fn create(j: *Job, config: Config) !*Audio {
        const a = try gpa.create(Audio);
        a.* = .{
            .job = j,
            .codec = if (std.mem.eql(u8, config.codec, "opus")) .opus else .aac,
            .encoder = undefined,
            .synth = .init(j.film, 0, settings.sound),
            .on_output = .bind(a, output, .{}),
            .on_error = .bind(j, encoderFailed, .{}),
        };
        a.encoder = .new(.{ .output = a.on_output, .@"error" = a.on_error });
        a.encoder.configure(config);
        return a;
    }

    fn fill(a: *Audio, until: f64) !void {
        while (a.synth.time() < until) {
            var planes: [2 * chunk]f32 = undefined;
            const at = a.synth.time();
            a.synth.render(planes[0..chunk], planes[chunk..]);
            const data: web.AudioData = .new(.{
                .format = @as([]const u8, "f32-planar"),
                .sampleRate = @as(u32, sound.rate),
                .numberOfFrames = @as(u32, chunk),
                .numberOfChannels = @as(u32, 2),
                .timestamp = @round(at * 1_000_000),
                .data = js.bytes(@as([]const f32, &planes)),
            });
            defer data.deinit();
            a.encoder.encode(data);
            data.close();
        }
    }

    fn output(a: *Audio, args: []const js.Value) void {
        if (a.job.over or args.len == 0) return;
        a.keep(.{ .h = args[0] }, if (args.len > 1) args[1] else .undefined) catch return abort(a.job, "The browser ran out of memory.");
    }

    fn keep(a: *Audio, packet: web.EncodedAudioChunk, metadata: js.Value) !void {
        if (a.config.len == 0 and @backingInt(metadata) > 1) {
            const config = try metadata.get("decoderConfig");
            defer config.deinit();
            if (@backingInt(config) > 1) {
                const description = try config.get("description");
                defer description.deinit();
                if (@backingInt(description) > 1) a.config = try description.bytesAlloc(gpa);
            }
        }
        if (a.packet == 0) {
            const duration = packet.duration();
            defer duration.deinit();
            a.packet = if (duration.float()) |d| @intFromFloat(@round(d * sound.rate / 1_000_000)) else |_| 1024;
        }
        try a.sizes.append(gpa, packet.byteLength());
        try a.job.take(packet.object(), packet.byteLength(), true);
    }

    fn track(a: *Audio) !mp4.Audio {
        if (a.sizes.items.len == 0 or (a.codec == .aac and a.config.len == 0)) return error.Incomplete;
        return .{ .codec = a.codec, .rate = sound.rate, .packet = a.packet, .config = a.config, .sizes = a.sizes.items };
    }

    fn end(a: *Audio) void {
        if (a.encoder.state() != .closed) a.encoder.close();
        a.encoder.deinit();
        a.on_output.release();
        a.on_error.release();
        a.sizes.deinit(gpa);
        gpa.free(a.config);
        gpa.destroy(a);
    }
};

fn soundFlushed(_: []const js.Value) void {
    if (job) |j| j.flushVideo();
}

fn polled(_: []const js.Value) void {
    const j = job orelse return;
    j.timer = false;
    j.wake();
}

fn flushed(_: []const js.Value) void {
    const j = job orelse return;
    j.finish() catch |err| {
        std.log.err("travel: finishing: {t}", .{err});
        abort(j, "The video couldn't be put together.");
    };
}

fn flushFailed(_: []const js.Value) void {
    if (job) |j| abort(j, "The video encoder stopped.");
}

fn encoderFailed(_: *Job, _: []const js.Value) void {
    if (job) |j| abort(j, "The video encoder stopped. Try a lower quality.");
}

fn abort(j: *Job, message: []const u8) void {
    j.end();
    report(.{ .phase = .failed, .message = message });
    schedule();
}

pub fn cancel() void {
    const j = job orelse return;
    j.end();
    report(.{ .phase = .ready });
    schedule();
}

/// High profile at the lowest level that fits the frame size and rate.
fn codec(size: [2]u32, fps: u32) []const u8 {
    const rate = @as(u64, (size[0] + 15) / 16) * ((size[1] + 15) / 16) * fps;
    return if (rate <= 245_760) "avc1.640028" else if (rate <= 522_240) "avc1.64002a" else if (rate <= 983_040) "avc1.640033" else "avc1.640034";
}

/// Call from an event handler: waits for the browser to confirm it can encode.
pub fn start() void {
    if (job != null) return;
    const f = film orelse return;
    const size = settings.size(settings.quality.short());
    const pixels: f64 = @floatFromInt(@as(u64, size[0]) * size[1] * settings.fps);
    const config = .{
        .codec = codec(size, settings.fps),
        .width = size[0],
        .height = size[1],
        .bitrate = @round(pixels * 0.22),
        .framerate = settings.fps,
        .latencyMode = @as([]const u8, "quality"),
        .avc = .{ .format = @as([]const u8, "avc") },
    };
    const unsupported: Status = .{ .phase = .failed, .message = "This browser can't encode that video. Try 1080p at 30 fps, or a current Chrome, Edge or Safari." };
    const known = js.global.get(js.Object, "VideoEncoder") catch return report(unsupported);
    known.deinit();
    const answer = js.awaitValue(web.VideoEncoder.isConfigSupported(config).h) catch return report(unsupported);
    defer answer.deinit();
    const supported = (js.Object{ .value = answer }).get(bool, "supported") catch false;
    if (!supported) return report(unsupported);
    const audio = if (settings.sound != .off) Audio.supported() else null;
    if (job != null) return;

    const j = gpa.create(Job) catch return;
    const channel: web.MessageChannel = .new();
    j.* = .{
        .film = f,
        .size = size,
        .fps = settings.fps,
        .total = @intFromFloat(@ceil(f.duration * @as(f64, @floatFromInt(settings.fps)))),
        .encoder = undefined,
        .channel = channel,
        .port = channel.port1(),
        .on_message = .bind(j, Job.onMessage, .{}),
        .on_output = .bind(j, Job.output, .{}),
        .on_error = .bind(j, encoderFailed, .{}),
    };
    j.encoder = .new(.{ .output = j.on_output, .@"error" = j.on_error });
    j.encoder.configure(config);
    if (audio) |a| j.audio = Audio.create(j, a) catch null;
    player.stop();
    j.port.addEventListener("message", j.on_message, null);
    j.port.start();
    if (raf != 0) web.window().cancelAnimationFrame(raf);
    raf = 0;
    job = j;
    report(.{ .phase = .exporting });
    j.wake();
}

fn fileName() ![]const u8 {
    var out: std.ArrayList(u8) = .empty;
    for (text.title) |ch| {
        if (std.ascii.isAlphanumeric(ch)) try out.append(gpa, std.ascii.toLower(ch)) else if (out.items.len > 0 and out.items[out.items.len - 1] != '-') try out.append(gpa, '-');
    }
    const stem = std.mem.trim(u8, out.items, "-");
    return std.fmt.allocPrint(gpa, "{s}-{s}.mp4", .{ if (stem.len > 0) stem else "travel", switch (settings.shape) {
        .wide => "16x9",
        .tall => "9x16",
        .square => "1x1",
    } });
}

fn save(url: []const u8, name: []const u8) void {
    const doc = web.document();
    defer doc.deinit();
    const a = doc.createElement("a", null).as(web.HtmlAnchorElement);
    defer a.deinit();
    a.setHref(url);
    a.setDownload(name);
    a.click();
}
