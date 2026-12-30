// An MP4 of H.264 video and optional sound: `head` holds everything before the samples, which follow in runs.
const std = @import("std");

pub const Sample = struct {
    size: u32,
    key: bool,
    /// Presentation time in frames; differs from the index when the encoder reorders.
    frame: u32,
};

pub const Track = struct {
    width: u16,
    height: u16,
    fps: u32,
    /// The AVCDecoderConfigurationRecord.
    avcc: []const u8,
    samples: []const Sample,
};

const Box = struct {
    out: *std.ArrayList(u8),
    gpa: std.mem.Allocator,

    fn open(b: Box, name: *const [4]u8) !usize {
        const at = b.out.items.len;
        try b.int(u32, 0);
        try b.bytes(name);
        return at;
    }

    fn full(b: Box, name: *const [4]u8, version_flags: u32) !usize {
        const at = try b.open(name);
        try b.int(u32, version_flags);
        return at;
    }

    fn close(b: Box, at: usize) void {
        std.mem.writeInt(u32, b.out.items[at..][0..4], @intCast(b.out.items.len - at), .big);
    }

    fn int(b: Box, comptime T: type, v: T) !void {
        var buf: [@sizeOf(T)]u8 = undefined;
        std.mem.writeInt(T, &buf, v, .big);
        try b.bytes(&buf);
    }

    fn ints(b: Box, values: []const u32) !void {
        for (values) |v| try b.int(u32, v);
    }

    fn bytes(b: Box, v: []const u8) !void {
        try b.out.appendSlice(b.gpa, v);
    }

    fn matrix(b: Box) !void {
        try b.ints(&.{ 0x10000, 0, 0, 0, 0x10000, 0, 0, 0, 0x40000000 });
    }
};

pub const Audio = struct {
    codec: enum { aac, opus },
    rate: u32,
    /// Samples per packet.
    packet: u32,
    /// The AudioSpecificConfig, for AAC.
    config: []const u8 = "",
    sizes: []const u32,
};

/// Consecutive samples of one track in the file.
pub const Run = struct { audio: bool, count: u32 };

pub const Movie = struct { video: Track, audio: ?Audio = null, runs: []const Run };

pub fn head(gpa: std.mem.Allocator, movie: Movie) ![]u8 {
    const track = movie.video;
    var out: std.ArrayList(u8) = .empty;
    errdefer out.deinit(gpa);
    const b: Box = .{ .out = &out, .gpa = gpa };
    const count: u32 = @intCast(track.samples.len);

    const ftyp = try b.open("ftyp");
    try b.bytes("isom");
    try b.int(u32, 0x200);
    try b.bytes("isomiso2avc1mp41");
    b.close(ftyp);

    const moov = try b.open("moov");
    const mvhd = try b.full("mvhd", 0);
    try b.ints(&.{ 0, 0, track.fps, count, 0x10000, 0x01000000, 0, 0 });
    try b.matrix();
    try b.ints(&.{ 0, 0, 0, 0, 0, 0, 3 });
    b.close(mvhd);

    var offsets: [2]usize = .{ 0, 0 };
    {
        const trak = try b.open("trak");
        const tkhd = try b.full("tkhd", 3);
        try b.ints(&.{ 0, 0, 1, 0, count, 0, 0, 0, 0 });
        try b.matrix();
        try b.ints(&.{ @as(u32, track.width) << 16, @as(u32, track.height) << 16 });
        b.close(tkhd);
        const m = try media(b, track.fps, count, "vide", "Video\x00");
        const vmhd = try b.full("vmhd", 1);
        try b.ints(&.{ 0, 0 });
        b.close(vmhd);
        try dataInfo(b);

        const stbl = try b.open("stbl");
        const stsd = try b.full("stsd", 0);
        try b.int(u32, 1);
        const avc1 = try b.open("avc1");
        try b.ints(&.{ 0, 1, 0, 0, 0, 0 });
        try b.int(u16, track.width);
        try b.int(u16, track.height);
        try b.ints(&.{ 0x480000, 0x480000, 0 });
        try b.int(u16, 1);
        try b.bytes(&@as([32]u8, @splat(0)));
        try b.int(u16, 24);
        try b.int(u16, 0xFFFF);
        const avcc = try b.open("avcC");
        try b.bytes(track.avcc);
        b.close(avcc);
        b.close(avc1);
        b.close(stsd);

        const stts = try b.full("stts", 0);
        try b.ints(&.{ 1, count, 1 });
        b.close(stts);

        const reordered = for (track.samples, 0..) |s, i| {
            if (s.frame != i) break true;
        } else false;
        if (reordered) {
            const ctts = try b.full("ctts", 0x01000000);
            try b.int(u32, count);
            for (track.samples, 0..) |s, i| {
                try b.int(u32, 1);
                try b.int(i32, @as(i32, @intCast(s.frame)) - @as(i32, @intCast(i)));
            }
            b.close(ctts);
        }

        const stss = try b.full("stss", 0);
        const keys_at = out.items.len;
        try b.int(u32, 0);
        var keys: u32 = 0;
        for (track.samples, 1..) |s, n| if (s.key) {
            try b.int(u32, @intCast(n));
            keys += 1;
        };
        std.mem.writeInt(u32, out.items[keys_at..][0..4], keys, .big);
        b.close(stss);

        const stsz = try b.full("stsz", 0);
        try b.ints(&.{ 0, count });
        for (track.samples) |s| try b.int(u32, s.size);
        b.close(stsz);
        offsets[0] = try chunks(b, movie.runs, false);
        for ([_]usize{ stbl, m.minf, m.mdia, trak }) |at| b.close(at);
    }
    if (movie.audio) |audio| {
        const packets: u32 = @intCast(audio.sizes.len);
        const samples = packets * audio.packet;
        const trak = try b.open("trak");
        const tkhd = try b.full("tkhd", 3);
        try b.ints(&.{ 0, 0, 2, 0, @intCast(@as(u64, samples) * track.fps / audio.rate), 0, 0, 0, 0x01000000 });
        try b.matrix();
        try b.ints(&.{ 0, 0 });
        b.close(tkhd);
        const m = try media(b, audio.rate, samples, "soun", "Sound\x00");
        const smhd = try b.full("smhd", 0);
        try b.int(u32, 0);
        b.close(smhd);
        try dataInfo(b);

        const stbl = try b.open("stbl");
        const stsd = try b.full("stsd", 0);
        try b.int(u32, 1);
        const entry = try b.open(if (audio.codec == .aac) "mp4a" else "Opus");
        try b.ints(&.{ 0, 1, 0, 0, 0x0002_0010, 0, audio.rate << 16 });
        switch (audio.codec) {
            .aac => {
                const n: u8 = @intCast(audio.config.len);
                const esds = try b.full("esds", 0);
                try b.bytes(&.{ 0x03, 23 + n, 0, 0, 0, 0x04, 15 + n, 0x40, 0x15, 0, 0, 0 });
                try b.ints(&.{ 0, 0 });
                try b.bytes(&.{ 0x05, n });
                try b.bytes(audio.config);
                try b.bytes(&.{ 0x06, 1, 2 });
                b.close(esds);
            },
            .opus => {
                const dops = try b.open("dOps");
                try b.bytes(&.{ 0, 2 });
                try b.int(u16, 312);
                try b.int(u32, audio.rate);
                try b.bytes(&.{ 0, 0, 0 });
                b.close(dops);
            },
        }
        b.close(entry);
        b.close(stsd);
        const stts = try b.full("stts", 0);
        try b.ints(&.{ 1, packets, audio.packet });
        b.close(stts);
        const stsz = try b.full("stsz", 0);
        try b.ints(&.{ 0, packets });
        for (audio.sizes) |size| try b.int(u32, size);
        b.close(stsz);
        offsets[1] = try chunks(b, movie.runs, true);
        for ([_]usize{ stbl, m.minf, m.mdia, trak }) |at| b.close(at);
    }
    b.close(moov);

    // A 64-bit size, so long 4K films fit.
    var total: u64 = 0;
    for (track.samples) |s| total += s.size;
    if (movie.audio) |audio| for (audio.sizes) |size| {
        total += size;
    };
    try b.int(u32, 1);
    try b.bytes("mdat");
    try b.int(u64, total + 16);

    var at: u64 = out.items.len;
    var next: [2]usize = .{ 0, 0 };
    for (movie.runs) |run| {
        const i = @intFromBool(run.audio);
        std.mem.writeInt(u64, out.items[offsets[i]..][0..8], at, .big);
        offsets[i] += 8;
        for (next[i]..next[i] + run.count) |n| at += if (run.audio) movie.audio.?.sizes[n] else track.samples[n].size;
        next[i] += run.count;
    }
    return out.toOwnedSlice(gpa);
}

fn media(b: Box, scale: u32, duration: u32, kind: *const [4]u8, name: []const u8) !struct { mdia: usize, minf: usize } {
    const mdia = try b.open("mdia");
    const mdhd = try b.full("mdhd", 0);
    try b.ints(&.{ 0, 0, scale, duration, 0x55C40000 });
    b.close(mdhd);
    const hdlr = try b.full("hdlr", 0);
    try b.int(u32, 0);
    try b.bytes(kind);
    try b.ints(&.{ 0, 0, 0 });
    try b.bytes(name);
    b.close(hdlr);
    return .{ .mdia = mdia, .minf = try b.open("minf") };
}

fn dataInfo(b: Box) !void {
    const dinf = try b.open("dinf");
    const dref = try b.full("dref", 0);
    try b.int(u32, 1);
    b.close(try b.full("url ", 1));
    b.close(dref);
    b.close(dinf);
}

/// Writes the chunk tables and returns where the offsets go once they're known.
fn chunks(b: Box, runs: []const Run, audio: bool) !usize {
    var n: u32 = 0;
    for (runs) |r| n += @intFromBool(r.audio == audio);
    const stsc = try b.full("stsc", 0);
    try b.int(u32, n);
    var i: u32 = 0;
    for (runs) |r| if (r.audio == audio) {
        i += 1;
        try b.ints(&.{ i, r.count, 1 });
    };
    b.close(stsc);
    const co64 = try b.full("co64", 0);
    try b.int(u32, n);
    const at = b.out.items.len;
    for (0..n) |_| try b.int(u64, 0);
    b.close(co64);
    return at;
}

test "boxes nest exactly and chunk offsets follow the runs" {
    const gpa = std.testing.allocator;
    const samples = [_]Sample{ .{ .size = 10, .key = true, .frame = 0 }, .{ .size = 5, .key = false, .frame = 2 }, .{ .size = 5, .key = false, .frame = 1 } };
    const bytes = try head(gpa, .{
        .video = .{ .width = 1920, .height = 1080, .fps = 30, .avcc = "\x01\x64\x00\x28", .samples = &samples },
        .audio = .{ .codec = .aac, .rate = 48000, .packet = 1024, .config = "\x11\x90", .sizes = &.{ 7, 8 } },
        .runs = &.{ .{ .audio = false, .count = 1 }, .{ .audio = true, .count = 2 }, .{ .audio = false, .count = 2 } },
    });
    defer gpa.free(bytes);

    var at: usize = 0;
    var names: [3][4]u8 = undefined;
    for (&names) |*name| {
        const size = std.mem.readInt(u32, bytes[at..][0..4], .big);
        name.* = bytes[at + 4 ..][0..4].*;
        at += if (size == 1) 16 else size;
    }
    try std.testing.expectEqualStrings("ftypmoovmdat", @as(*const [12]u8, @ptrCast(&names)));
    try std.testing.expectEqual(bytes.len, at);
    try std.testing.expectEqual(@as(u64, 51), std.mem.readInt(u64, bytes[bytes.len - 8 ..][0..8], .big));
    const video = std.mem.indexOf(u8, bytes, "co64").?;
    const audio = std.mem.lastIndexOf(u8, bytes, "co64").?;
    try std.testing.expectEqual(bytes.len, std.mem.readInt(u64, bytes[video + 12 ..][0..8], .big));
    try std.testing.expectEqual(bytes.len + 25, std.mem.readInt(u64, bytes[video + 20 ..][0..8], .big));
    try std.testing.expectEqual(bytes.len + 10, std.mem.readInt(u64, bytes[audio + 12 ..][0..8], .big));
    try std.testing.expect(std.mem.indexOf(u8, bytes, "ctts") != null);
}
