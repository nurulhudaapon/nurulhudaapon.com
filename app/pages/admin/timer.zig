//! Calls `func` after `delay_ms` on a browser task; starting again cancels the pending call.
pub fn Timer(comptime delay_ms: i64, comptime func: fn () void) type {
    return struct {
        var pending: ?std.Io.Future(void) = null;

        pub fn start() void {
            const io = zx.Io.Web.io();
            pending = io.concurrent(run, .{ io, pending }) catch return;
        }

        fn run(io: std.Io, prev: ?std.Io.Future(void)) void {
            if (prev) |p| {
                var task = p;
                task.cancel(io);
            }
            io.sleep(.fromMilliseconds(delay_ms), .awake) catch return;
            func();
        }
    };
}

const std = @import("std");
const zx = @import("zx");
