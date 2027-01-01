// Renders post previews through `zx.client.Worker` so markdown stays out of the page's wasm.
const std = @import("std");
const posts = @import("../../../../blog/posts.zig");

pub const Preview = posts.Preview;

pub fn render(gpa: std.mem.Allocator, markdown: []const u8) error{PreviewFailed}!Preview {
    return posts.preview(gpa, markdown) catch |err| {
        std.log.err("preview: {t}", .{err});
        return error.PreviewFailed;
    };
}
