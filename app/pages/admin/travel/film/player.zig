// Plays the film's sound along with the preview.
const std = @import("std");
const zx = @import("zx");
const travel = @import("../../../../travel.zig");

const web = zx.client.web;
const sound = travel.sound;
const Film = travel.film.Film;

const chunk = sound.rate / 8;

var ctx: ?web.AudioContext = null;
/// What's playing goes through this, so letting go of it silences everything already scheduled.
var gain: ?web.GainNode = null;
var synth: sound.Synth = undefined;
/// The context's time at the film's start.
var origin: f64 = 0;

/// Where in the film the sound is, once it plays.
pub fn clock() ?f64 {
    if (gain == null) return null;
    return ctx.?.currentTime() - origin;
}

/// Call every frame while playing; starts at `time` or tops up.
pub fn keep(film: Film, time: f64, style: sound.Style) void {
    if (ctx == null) ctx = .new(.{ .sampleRate = sound.rate });
    const c = ctx.?;
    if (c.state() != .running) {
        const p = c.@"resume"();
        p.deinit();
        return;
    }
    if (gain == null) begin(c, film, time, style);
    while (synth.time() < c.currentTime() - origin + 0.5) push(c);
}

fn begin(c: web.AudioContext, film: Film, time: f64, style: sound.Style) void {
    stop();
    const g = c.createGain();
    const out = c.destination();
    defer out.deinit();
    const node = g.connect(out, null, null);
    node.deinit();
    gain = g;
    synth = .init(film, time, style);
    origin = c.currentTime() + 0.05 - time;
}

fn push(c: web.AudioContext) void {
    var left: [chunk]f32 = undefined;
    var right: [chunk]f32 = undefined;
    const at = origin + synth.time();
    synth.render(&left, &right);
    const buffer = c.createBuffer(2, chunk, sound.rate);
    defer buffer.deinit();
    buffer.copyToChannel(@as([]const f32, &left), 0, null);
    buffer.copyToChannel(@as([]const f32, &right), 1, null);
    const source = c.createBufferSource();
    defer source.deinit();
    source.setBuffer(buffer);
    const node = source.connect(gain.?, null, null);
    node.deinit();
    source.start(at, null, null);
}

pub fn stop() void {
    const g = gain orelse return;
    g.disconnect();
    g.deinit();
    gain = null;
}
