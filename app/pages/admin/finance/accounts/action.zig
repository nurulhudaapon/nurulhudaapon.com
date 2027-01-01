const std = @import("std");
const finance = @import("../../../../finance.zig");

pub fn commit(next: anytype, result: anyerror!void) bool {
    result catch |err| {
        next.err = if (err == error.InvalidName) "Pick a valid asset class." else blk: {
            std.log.err("admin: finance account action failed: {any}", .{err});
            break :blk "Something went wrong. Check the server logs.";
        };
        return false;
    };
    finance.changed();
    next.err = "";
    return true;
}
