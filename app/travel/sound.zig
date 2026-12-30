// The film's sound, synthesized from what happens in it in one of a few styles.
const std = @import("std");
const film_mod = @import("film.zig");
const Stop = @import("Stop.zig");
const Film = film_mod.Film;

pub const rate = 48_000;
const tau = 2 * std.math.pi;
const dt = 1.0 / @as(f64, rate);

/// Slow controls, such as levels and filters, move once per block.
const block = 64;

const Noise = struct {
    prng: std.Random.DefaultPrng,

    fn next(n: *Noise) f64 {
        return @as(f64, @floatFromInt(@as(i32, @truncate(@as(i64, @bitCast(n.prng.next())))))) / 2147483648.0;
    }
};

/// A state-variable filter: low and band outputs, stable while it's swept.
const Filter = struct {
    low: f64 = 0,
    band: f64 = 0,

    fn run(f: *Filter, in: f64, hz: f64, damp: f64) struct { low: f64, band: f64 } {
        const g = @tan(std.math.pi * @min(hz, 16_000) * dt);
        const a = 1 / (1 + g * (g + damp));
        const v3 = in - f.low;
        const band = a * f.band + a * g * v3;
        const low = f.low + g * band;
        f.band = 2 * band - f.band;
        f.low = 2 * low - f.low;
        return .{ .low = low, .band = band };
    }
};

pub const Style = enum {
    calm,
    ocean,
    music_box,
    journey,
    off,

    pub fn label(s: Style) []const u8 {
        return switch (s) {
            .calm => "Calm",
            .ocean => "Ocean waves",
            .music_box => "Music box",
            .journey => "Vehicles",
            .off => "No sound",
        };
    }

    fn mix(s: Style) Mix {
        return switch (s) {
            .calm => .{ .air = 0.35, .pad = 1, .chime = 1 },
            .ocean => .{ .waves = 1, .pad = 0.45, .chime = 0.8 },
            .music_box => .{ .air = 0.15, .pad = 0.6, .box = 1, .chime = 0.6 },
            .journey => .{ .air = 0.6, .ride = 1, .pad = 0.35, .chime = 0.8, .shutter = 1 },
            .off => .{},
        };
    }
};

/// How loud each layer is.
const Mix = struct { air: f64 = 0, ride: f64 = 0, waves: f64 = 0, pad: f64 = 0, box: f64 = 0, chime: f64 = 0, shutter: f64 = 0 };

const Side = struct { wind: Filter = .{}, body: Filter = .{}, tick: Filter = .{}, surf: Filter = .{} };

/// Semitones from middle C.
const chords = [_][4]f64{
    .{ -12, -5, -1, 4 },
    .{ -15, -8, -5, 0 },
    .{ -19, -12, -3, 4 },
    .{ -17, -10, -1, 4 },
};
const beat = 0.6;
const chord_time = 12 * beat;

fn pitch(semitones: f64) f64 {
    return 261.63 * @exp2(semitones / 12);
}

fn chordAt(t: f64) [4]f64 {
    return chords[@as(usize, @intFromFloat(@max(0, t) / chord_time)) % chords.len];
}

pub const Synth = struct {
    film: Film,
    style: Style,
    sample: u64 = 0,
    noise: [2]Noise = .{ .{ .prng = .init(1) }, .{ .prng = .init(2) } },
    sides: [2]Side = .{ .{}, .{} },
    phase: f64 = 0,
    tone: Filter = .{},

    pub fn init(film: Film, at: f64, style: Style) Synth {
        return .{ .film = film, .style = style, .sample = @intFromFloat(@max(0, at) * rate) };
    }

    pub fn time(s: Synth) f64 {
        return @as(f64, @floatFromInt(s.sample)) * dt;
    }

    /// Fills both channels with what follows the last call.
    pub fn render(s: *Synth, left: []f32, right: []f32) void {
        var i: usize = 0;
        while (i < left.len) {
            const n = @min(block, left.len - i);
            s.fill(left[i..][0..n], right[i..][0..n]);
            i += n;
        }
    }

    fn fill(s: *Synth, left: []f32, right: []f32) void {
        const start = s.time();
        const f = s.film;
        const m = f.moment(start);
        const mix = s.style.mix();
        const edge = @min(1, start / 1.5) * std.math.clamp((f.duration - start) / 2.5, 0, 1);

        // Diving and climbing make the wind swell.
        const ahead = f.moment(start + 0.05).camera.distance;
        const rush = std.math.clamp(@abs(@log(ahead / m.camera.distance)) / 0.05 / 1.6, 0, 1);
        const wind_hz = 170 + 260 * rush + 40 * @sin(start * 0.7);
        const wind = (0.08 + 0.3 * rush) * mix.air;

        var ride: Ride = .{};
        if (mix.ride > 0) if (m.leg) |i| {
            const leg = f.legs[i];
            const u = (start - leg.t0) / (leg.t1 - leg.t0);
            ride = .of(leg.mode, u, start - leg.t0);
        };

        const pad: Pad = .init(start, mix.pad);
        const chimes: Notes = .arrivals(f, start, mix.chime);
        const box: Notes = .box(start, mix.box);
        var surf: [2]struct { hz: f64, level: f64 } = undefined;
        for (&surf, [_]f64{ 0, 1.3 }) |*w, late| {
            const swell = wave(start - late, 9.5) + 0.6 * wave(start - late + 4, 14);
            w.* = .{ .hz = 260 + 420 * swell, .level = (0.12 + 0.5 * swell) * mix.waves };
        }

        for (left, right) |*l, *r| {
            const t = s.time();
            s.sample += 1;
            s.phase = @mod(s.phase + ride.pitch * dt, 1);
            var engine: f64 = 0;
            if (ride.engine > 0) {
                for ([_]f64{ 1, 2, 3 }, [_]f64{ 1, 0.45, 0.15 }) |h, a| engine += a * @sin(tau * s.phase * h);
                engine = s.tone.run(engine * (1 - ride.chug + ride.chug * (0.5 + 0.5 * @sin(tau * @mod(s.phase * 0.5, 1)))), 260, 1.4).low * ride.engine;
            }
            const click = if (mix.ride > 0) s.clicks(t, ride, mix.shutter) else 0;
            for ([_]*f32{ l, r }, 0..) |out, side| {
                const n = s.noise[side].next();
                const sd = &s.sides[side];
                const pan = 1 + ride.pan * @as(f64, if (side == 0) -1 else 1);
                var sum = pad.at(t, side) + chimes.at(t, side) + box.at(t, side) + engine;
                sum += sd.wind.run(n, wind_hz, 1.6).low * wind;
                if (mix.waves > 0) sum += sd.surf.run(n, surf[side].hz, 1.8).low * surf[side].level;
                if (mix.ride > 0) {
                    const body = sd.body.run(n, ride.hz, ride.damp);
                    sum += (if (ride.banded) body.band else body.low) * ride.level * pan;
                    sum += sd.tick.run(n, 700, 1.2).low * click;
                }
                out.* = @floatCast(std.math.tanh(sum * edge) * 0.9);
            }
        }
    }

    /// Loudness of the short noises: the shutter, footsteps and rail joints.
    fn clicks(s: *Synth, t: f64, ride: Ride, shutter: f64) f64 {
        var sum: f64 = 0;
        for (s.film.nodes) |n| {
            if (t < n.t0) break;
            if (t > n.t1 + 0.3) continue;
            for (0..n.photos.len) |i| {
                const age = t - n.photoAt(i);
                for ([_]f64{ 0, 0.09 }, [_]f64{ 0.5, 0.3 }) |delay, level| sum += shutter * level * tap(age - delay, 60);
            }
        }
        if (ride.every > 0) {
            const age = @mod(t, ride.every);
            for (ride.beats) |at| sum += ride.tick * tap(age - at, 28);
        }
        return sum;
    }
};

fn tap(age: f64, decay: f64) f64 {
    return if (age < 0) 0 else @min(1, age / 0.008) * @exp(-age * decay);
}

/// One breaker rolling in and out, 0 to 1.
fn wave(t: f64, every: f64) f64 {
    const x = 0.5 - 0.5 * @cos(tau * t / every);
    return x * x;
}

/// Slow chords that melt into each other.
const Pad = struct {
    hz: [2][4]f64,
    level: [2]f64,

    fn init(t: f64, level: f64) Pad {
        var p: Pad = .{ .hz = undefined, .level = undefined };
        const x = @min(1, @mod(t, chord_time) / 3) * std.math.pi / 2;
        p.level = .{ 0.042 * level * @sin(x), if (t < chord_time) 0 else 0.042 * level * @cos(x) };
        for (&p.hz, [_]f64{ t, t - chord_time }) |*hz, when| {
            for (hz, chordAt(when)) |*h, note| h.* = pitch(note);
        }
        return p;
    }

    fn at(p: Pad, t: f64, side: usize) f64 {
        var sum: f64 = 0;
        const detune: f64 = if (side == 0) 0.9988 else 1.0012;
        for (p.hz, p.level) |chord, level| {
            if (level == 0) continue;
            for (chord, 0..) |hz, i| {
                const breath = 0.8 + 0.2 * @sin(t * (0.5 + 0.13 * @as(f64, @floatFromInt(i))));
                const angle = tau * @mod(hz * detune * t, 1);
                sum += level * breath * (@sin(angle) + 0.22 * @sin(2 * angle));
            }
        }
        return sum;
    }
};

/// Struck notes, each with two fading echoes.
const Notes = struct {
    list: [8]Note = undefined,
    len: usize = 0,

    const Note = struct { from: f64, hz: f64, level: f64, attack: f64, decay: f64, pan: f64 };
    const tail = 4.5;

    fn add(n: *Notes, note: Note) void {
        if (n.len == n.list.len) return;
        n.list[n.len] = note;
        n.len += 1;
    }

    fn arrivals(f: Film, t: f64, level: f64) Notes {
        var n: Notes = .{};
        if (level == 0) return n;
        // The latest ones first, in case there are too many.
        var i = f.nodes.len;
        while (i > 0) {
            i -= 1;
            const node = f.nodes[i];
            if (node.t0 > t + 0.01) continue;
            if (t - node.t0 > tail) break;
            const steps = [_]f64{ 4, 7, 9, 14, 16 };
            n.add(.{ .from = node.t0, .hz = pitch(if (node.home) -5 else steps[i % steps.len]), .level = 0.1 * level, .attack = 0.045, .decay = 1.7, .pan = 0 });
        }
        return n;
    }

    fn box(t: f64, level: f64) Notes {
        var n: Notes = .{};
        if (level == 0) return n;
        const now: i64 = @intFromFloat(@ceil(t / beat));
        for (0..n.list.len) |back| {
            const k = now - @as(i64, @intCast(back));
            if (k < 0) break;
            const step: usize = @intCast(@mod(k, 12));
            const order = [_]?usize{ 0, 2, 3, 1, null, 2, 3, 2, 1, null, 3, null };
            const voice = order[step] orelse continue;
            const from = @as(f64, @floatFromInt(k)) * beat;
            n.add(.{ .from = from, .hz = pitch(chordAt(from + 0.01)[voice] + 12), .level = level * @as(f64, if (step == 0) 0.085 else 0.062), .attack = 0.012, .decay = 2.4, .pan = if (k & 1 == 0) -0.35 else 0.35 });
        }
        return n;
    }

    fn at(n: Notes, t: f64, side: usize) f64 {
        var sum: f64 = 0;
        for (n.list[0..n.len]) |note| {
            for ([_]f64{ 0, 0.41, 0.83 }, [_]f64{ 1, 0.32, 0.13 }, [_]f64{ note.pan, -0.5, 0.5 }) |delay, level, pan| {
                const age = t - note.from - delay;
                if (age <= 0) continue;
                const rise = @min(1, age / note.attack);
                const angle = tau * @mod(note.hz * age, 1);
                const gain = 1 + pan * @as(f64, if (side == 0) -1 else 1);
                sum += gain * level * note.level * rise * rise * (3 - 2 * rise) * @exp(-age * note.decay) * (@sin(angle) + 0.18 * @exp(-age * 3) * @sin(2 * angle));
            }
        }
        return sum;
    }
};

const Ride = struct {
    /// The rolling noise: loudness, colour and direction.
    level: f64 = 0,
    hz: f64 = 200,
    damp: f64 = 1,
    banded: bool = false,
    pan: f64 = 0,
    engine: f64 = 0,
    pitch: f64 = 60,
    chug: f64 = 0,
    /// Repeated ticks: seconds apart, when within that, and how loud.
    every: f64 = 0,
    beats: []const f64 = &.{},
    tick: f64 = 0,

    fn of(mode: Stop.Mode, u: f64, age: f64) Ride {
        const swell = @sin(std.math.pi * std.math.clamp(u, 0, 1));
        const on = @min(1, 4 * swell);
        // Speeds up, cruises and slows down.
        const speed = std.math.pow(f64, @max(0, swell), 0.5);
        return switch (mode) {
            .flight => .{ .level = 0.3 * swell, .hz = 180 + 380 * swell, .damp = 1.4, .banded = true, .pan = 0.5 * (2 * u - 1), .engine = 0.05 * on, .pitch = 70 + 40 * speed },
            .car, .auto => .{ .level = 0.3 * on, .hz = 130 + 130 * speed, .damp = 1.6, .engine = 0.08 * on, .pitch = 48 + 40 * speed },
            .motorcycle => .{ .level = 0.2 * on, .hz = 240, .damp = 1.6, .engine = 0.12 * on, .pitch = 55 + 45 * speed, .chug = 0.5 },
            .bus => .{ .level = 0.35 * on, .hz = 130 + 90 * speed, .damp = 1.6, .engine = 0.1 * on, .pitch = 40 + 24 * speed, .chug = 0.25 },
            .train => .{ .level = 0.45 * on, .hz = 170, .damp = 1.6, .every = 0.75, .beats = &.{ 0, 0.16 }, .tick = 0.3 * on },
            .ferry => .{ .level = on * (0.2 + 0.4 * (0.5 - 0.5 * @cos(age * 1.8))), .hz = 330 + 130 * @sin(age * 0.9), .damp = 1.6, .engine = 0.05 * on, .pitch = 46, .chug = 0.3 },
            .walk => .{ .every = 0.58, .beats = &.{0}, .tick = 0.4 * on },
        };
    }
};

const testing = std.testing;

fn loudness(samples: []const f32) f64 {
    var sum: f64 = 0;
    for (samples) |x| sum += @as(f64, x) * x;
    return @sqrt(sum / @as(f64, @floatFromInt(samples.len)));
}

test "every style is heard, gentle, never clips and ends silent" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    const d = std.time.s_per_day;
    for (std.enums.values(Style)) |style| for (std.enums.values(Stop.Mode)) |mode| {
        if (style != .journey and mode != .flight) continue;
        const film = (try film_mod.direct(a, &.{
            .{ .place = "A", .lat = 7, .lng = 80, .arrived = 0, .left = d },
            .{ .place = "B", .lat = 7.5, .lng = 80.5, .arrived = d, .left = 2 * d, .mode = mode, .photos = &.{.{ .id = 1, .width = 3, .height = 2 }} },
        }, .{})).?;
        const n: usize = @intFromFloat(film.duration * rate);
        const left = try a.alloc(f32, n);
        const right = try a.alloc(f32, n);
        var synth: Synth = .init(film, 0, style);
        synth.render(left, right);
        if (style == .off) {
            try testing.expectEqual(0, loudness(left));
            continue;
        }
        const steps = try a.alloc(f32, n - 1);
        for (steps, left[0 .. n - 1], left[1..]) |*x, l, next| x.* = next - l;
        for (left, right) |l, r| try testing.expect(@abs(l) <= 0.6 and @abs(r) <= 0.6);
        const leg = film.legs[0];
        const mid: usize = @intFromFloat((leg.t0 + leg.t1) / 2 * rate);
        try testing.expect(loudness(left[mid - rate / 2 ..][0..rate]) > 0.012);
        try testing.expect(loudness(left[n - 200 ..]) < 0.001);
        // Hiss and clicks change fast from sample to sample; soft sounds don't.
        try testing.expect(loudness(steps) < 0.12 * loudness(left));
    };
}
