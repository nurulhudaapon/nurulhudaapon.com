// The post editor's heavy lifting, run through `zx.worker` so markdown,
// tree-sitter and libwebp stay out of the page's client wasm.
const std = @import("std");
const posts = @import("../../../../blog.zig").posts;
const webp = @import("webp");

pub const Preview = posts.Preview;

pub fn render(gpa: std.mem.Allocator, markdown: []const u8) !Preview {
    return posts.preview(gpa, markdown);
}

/// `quality` is 0–100.
pub fn encodeWebp(gpa: std.mem.Allocator, rgba: []const u8, width: u32, height: u32, quality: f32) ![]u8 {
    return webp.encodeRgba(gpa, rgba, width, height, quality);
}
