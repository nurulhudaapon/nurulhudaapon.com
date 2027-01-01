const std = @import("std");
const kit = @import("kit");
const calendars = @import("../../../../schedule/calendars.zig");

pub fn fail(card: anytype, err: anyerror) void {
    var next = card.get();
    next.flash = failure(err);
    card.set(next);
}

pub fn failure(err: anyerror) kit.Flash {
    return .{ .kind = .err, .text = errorText(err) };
}

pub fn errorText(err: anyerror) []const u8 {
    return calendars.message(err) orelse {
        std.log.err("admin: calendar action failed: {any}", .{err});
        return "Something went wrong. Check the server logs.";
    };
}

pub fn timestamp(io: std.Io) i64 {
    return std.Io.Timestamp.now(io, .real).toSeconds();
}
