//! Image sizes and blurred placeholders: kept in each image's bucket metadata and
//! written into post HTML, so pages reserve the space and show something while images load.
const std = @import("std");
const Allocator = std.mem.Allocator;
const Writer = std.Io.Writer;

pub const Info = struct {
    width: u32,
    height: u32,
    /// A tiny `data:image/…;base64,…` image, or empty.
    placeholder: []const u8 = "",

    /// From untrusted strings (query parameters, metadata); null when invalid.
    pub fn parse(width: []const u8, height: []const u8, placeholder: []const u8) ?Info {
        const w = std.fmt.parseInt(u32, width, 10) catch return null;
        const h = std.fmt.parseInt(u32, height, 10) catch return null;
        if (w == 0 or h == 0 or w > max_side or h > max_side) return null;
        if (placeholder.len > 0 and !validPlaceholder(placeholder)) return null;
        return .{ .width = w, .height = h, .placeholder = placeholder };
    }

    /// `background` CSS showing the placeholder blurred, or empty.
    pub fn style(info: Info, w: *Writer) !void {
        if (info.placeholder.len == 0) return;
        try w.writeAll("background:center/cover no-repeat url(data:image/svg+xml,");
        var svg_buf: [max_placeholder + 512]u8 = undefined;
        var svg: Writer = .fixed(&svg_buf);
        try svg.print(
            "<svg xmlns='http://www.w3.org/2000/svg' viewBox='0 0 {d} {d}'><filter id='b' color-interpolation-filters='sRGB'>" ++
                "<feGaussianBlur stdDeviation='{d}'/><feComponentTransfer><feFuncA type='discrete' tableValues='1 1'/></feComponentTransfer></filter>" ++
                "<image width='100%' height='100%' preserveAspectRatio='none' filter='url(#b)' href='{s}'/></svg>",
            .{ info.width, info.height, @max(info.width, info.height) / 30 + 1, info.placeholder },
        );
        for (svg.buffered()) |c| switch (c) {
            ' ', '"', '\'', '(', ')', '<', '>', '#', '%', '\\' => try w.print("%{X:0>2}", .{c}),
            else => try w.writeByte(c),
        };
        try w.writeByte(')');
    }

    /// ` width="…" height="…"` and the placeholder `style`, for an `<img>`.
    pub fn writeAttrs(info: Info, w: *Writer) !void {
        try w.print(" width=\"{d}\" height=\"{d}\"", .{ info.width, info.height });
        if (info.placeholder.len == 0) return;
        try w.writeAll(" style=\"");
        try info.style(w);
        try w.writeByte('"');
    }
};

pub const max_side = 20_000;
/// Bucket metadata is limited to 2 KB per object.
pub const max_placeholder = 1500;

fn validPlaceholder(p: []const u8) bool {
    if (p.len > max_placeholder) return false;
    inline for (.{ "data:image/webp;base64,", "data:image/png;base64,", "data:image/jpeg;base64," }) |prefix| {
        if (std.mem.startsWith(u8, p, prefix)) {
            for (p[prefix.len..]) |c| if (!std.ascii.isAlphanumeric(c) and c != '+' and c != '/' and c != '=') return false;
            return p.len > prefix.len;
        }
    }
    return false;
}

pub const Infos = std.StringHashMapUnmanaged(Info);

/// The `src` of each `<img>` in `html`.
pub fn imageSrcs(arena: Allocator, html: []const u8) ![]const []const u8 {
    var srcs: std.ArrayList([]const u8) = .empty;
    var it: Tags = .{ .html = html };
    while (it.next()) |tag| if (attr(tag, "src")) |src| try srcs.append(arena, src);
    return srcs.items;
}

/// `html` with each `<img>` found in `infos` (by `src`) given its size and placeholder.
pub fn annotate(arena: Allocator, html: []const u8, infos: *const Infos) ![]const u8 {
    var out: Writer.Allocating = .init(arena);
    var done: usize = 0;
    var it: Tags = .{ .html = html };
    while (it.next()) |tag| {
        const src = attr(tag, "src") orelse continue;
        const info = infos.get(src) orelse continue;
        if (attr(tag, "width") != null or attr(tag, "style") != null) continue;
        const at = @intFromPtr(tag.ptr) - @intFromPtr(html.ptr) + "<img".len;
        try out.writer.writeAll(html[done..at]);
        try info.writeAttrs(&out.writer);
        done = at;
    }
    try out.writer.writeAll(html[done..]);
    return out.written();
}

const Tags = struct {
    html: []const u8,
    i: usize = 0,

    /// The next `<img …>` tag, without its closing `>`.
    fn next(t: *Tags) ?[]const u8 {
        while (std.mem.indexOfPos(u8, t.html, t.i, "<img")) |start| {
            const end = std.mem.indexOfScalarPos(u8, t.html, start, '>') orelse return null;
            t.i = end;
            const after = t.html[start + "<img".len];
            if (after == ' ' or after == '\n' or after == '\t') return t.html[start..end];
        }
        return null;
    }
};

fn attr(tag: []const u8, comptime name: []const u8) ?[]const u8 {
    const key = " " ++ name ++ "=\"";
    const start = (std.mem.indexOf(u8, tag, key) orelse return null) + key.len;
    const end = std.mem.indexOfScalarPos(u8, tag, start, '"') orelse return null;
    return tag[start..end];
}

const testing = std.testing;

test "parse validates sizes and placeholders" {
    try testing.expectEqual(Info{ .width = 1600, .height = 900 }, Info.parse("1600", "900", "").?);
    try testing.expect(Info.parse("0", "900", "") == null);
    try testing.expect(Info.parse("1600", "x", "") == null);
    try testing.expect(Info.parse("1600", "900", "data:image/webp;base64,UklG+/=") != null);
    try testing.expect(Info.parse("1600", "900", "data:image/webp;base64,\"><script>") == null);
    try testing.expect(Info.parse("1600", "900", "data:text/html;base64,AAAA") == null);
    try testing.expect(Info.parse("1600", "900", "data:image/webp;base64,") == null);
}

test "annotate adds size and placeholder to known images only" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    const html =
        \\<p><img src="/blog/images/a/x.webp" alt="X" /></p><img src="/blog/images/a/y.png" alt="" />
        \\<img src="https://example.com/z.png" alt="" /><img width="5" src="/blog/images/a/x.webp" />
    ;
    try testing.expectEqual(4, (try imageSrcs(a, html)).len);
    var infos: Infos = .empty;
    try infos.put(a, "/blog/images/a/x.webp", .{ .width = 32, .height = 16, .placeholder = "data:image/webp;base64,AAAA" });
    try infos.put(a, "/blog/images/a/y.png", .{ .width = 10, .height = 20 });
    const out = try annotate(a, html, &infos);
    try testing.expectEqualStrings(
        \\<p><img width="32" height="16" style="background:center/cover no-repeat url(data:image/svg+xml,%3Csvg%20xmlns=%27http://www.w3.org/2000/svg%27%20viewBox=%270%200%2032%2016%27%3E%3Cfilter%20id=%27b%27%20color-interpolation-filters=%27sRGB%27%3E%3CfeGaussianBlur%20stdDeviation=%272%27/%3E%3CfeComponentTransfer%3E%3CfeFuncA%20type=%27discrete%27%20tableValues=%271%201%27/%3E%3C/feComponentTransfer%3E%3C/filter%3E%3Cimage%20width=%27100%25%27%20height=%27100%25%27%20preserveAspectRatio=%27none%27%20filter=%27url%28%23b%29%27%20href=%27data:image/webp;base64,AAAA%27/%3E%3C/svg%3E)" src="/blog/images/a/x.webp" alt="X" /></p><img width="10" height="20" src="/blog/images/a/y.png" alt="" />
        \\<img src="https://example.com/z.png" alt="" /><img width="5" src="/blog/images/a/x.webp" />
    , out);
}
