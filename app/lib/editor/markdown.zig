//! The editor's document model and its markdown/HTML forms. Pure Zig, so it runs
//! anywhere: server, worker or browser.
const std = @import("std");

const Allocator = std.mem.Allocator;
const Writer = std.Io.Writer;

/// Inline text is kept as inline markdown; `code` and `raw` hold literal text.
pub const Block = union(enum) {
    paragraph: []const u8,
    heading: struct { level: u3, text: []const u8 },
    quote: []const u8,
    /// Alert syntax: `> [!NOTE]`.
    callout: struct { kind: []const u8, text: []const u8 },
    item: struct { ordered: bool, depth: u8, text: []const u8 },
    code: struct { lang: []const u8, text: []const u8 },
    /// `attrs` keeps anything after the URL, e.g. `align="center"`.
    image: struct { src: []const u8, alt: []const u8, attrs: []const u8 = "" },
    divider,
    /// Markdown the editor doesn't model (tables, HTML, embeds), kept verbatim.
    raw: []const u8,
};

pub fn parse(gpa: Allocator, md: []const u8) ![]Block {
    var blocks: std.ArrayList(Block) = .empty;
    errdefer blocks.deinit(gpa);

    var lines: Lines = .{ .src = md };
    while (lines.peek()) |line| {
        const trimmed = std.mem.trim(u8, line, " \t\r");
        if (trimmed.len == 0) {
            _ = lines.next();
            continue;
        }
        try blocks.append(gpa, try parseBlock(gpa, &lines, line, trimmed));
    }
    return blocks.toOwnedSlice(gpa);
}

fn parseBlock(gpa: Allocator, lines: *Lines, line: []const u8, trimmed: []const u8) !Block {
    if (fence(trimmed)) |f| {
        _ = lines.next();
        const start = lines.pos;
        var end = start;
        while (lines.next()) |l| {
            if (std.mem.startsWith(u8, std.mem.trim(u8, l, " \t\r"), f.marker)) break;
            end = lines.pos;
        }
        return .{ .code = .{ .lang = f.lang, .text = std.mem.trimEnd(u8, lines.src[start..end], "\r\n") } };
    }
    if (heading(trimmed)) |h| {
        _ = lines.next();
        return .{ .heading = h };
    }
    if (isRule(trimmed)) {
        _ = lines.next();
        return .divider;
    }
    if (trimmed[0] == '>') return quote(gpa, lines);
    if (listItem(line)) |item| {
        _ = lines.next();
        return .{ .item = item };
    }
    if (image(trimmed)) |img| {
        _ = lines.next();
        return .{ .image = img };
    }
    if (isRawStart(trimmed)) return .{ .raw = lines.takeUntil(isBlank) };
    return .{ .paragraph = lines.takeUntil(endsParagraph) };
}

fn quote(gpa: Allocator, lines: *Lines) !Block {
    var text: std.ArrayList(u8) = .empty;
    errdefer text.deinit(gpa);
    var kind: ?[]const u8 = null;
    while (lines.peek()) |l| {
        const t = std.mem.trim(u8, l, " \t\r");
        if (t.len == 0 or t[0] != '>') break;
        _ = lines.next();
        const body = std.mem.trim(u8, t[1..], " \t");
        if (kind == null and text.items.len == 0 and std.mem.startsWith(u8, body, "[!") and std.mem.endsWith(u8, body, "]")) {
            kind = body[2 .. body.len - 1];
            continue;
        }
        if (text.items.len > 0) try text.append(gpa, '\n');
        try text.appendSlice(gpa, body);
    }
    const owned = try text.toOwnedSlice(gpa);
    return if (kind) |k| .{ .callout = .{ .kind = k, .text = owned } } else .{ .quote = owned };
}

pub fn serialize(gpa: Allocator, blocks: []const Block) ![]u8 {
    var out: Writer.Allocating = .init(gpa);
    errdefer out.deinit();
    try write(&out.writer, blocks);
    return out.toOwnedSlice();
}

pub fn write(w: *Writer, blocks: []const Block) Writer.Error!void {
    var numbers: [8]u32 = @splat(0);
    for (blocks, 0..) |block, i| {
        const same_list = block == .item and i > 0 and blocks[i - 1] == .item and
            (block.item.depth > 0 or blocks[i - 1].item.depth > 0 or block.item.ordered == blocks[i - 1].item.ordered);
        if (i > 0) try w.writeAll(if (same_list) "\n" else "\n\n");
        if (!same_list) numbers = @splat(0);
        switch (block) {
            .paragraph => |t| {
                // Text that would read back as another block stays a paragraph.
                if (t.len > 0 and endsParagraph(t) and !isBlank(t) and image(t) == null) try w.writeByte('\\');
                try w.writeAll(t);
            },
            .heading => |h| try w.print("{s} {s}", .{ "######"[0..h.level], h.text }),
            .quote => |t| try prefixed(w, "> ", t),
            .callout => |c| {
                try w.print("> [!{s}]\n", .{c.kind});
                try prefixed(w, "> ", c.text);
            },
            .item => |it| {
                const d = @min(it.depth, numbers.len - 1);
                @memset(numbers[d + 1 ..], 0);
                try w.splatByteAll(' ', @as(usize, it.depth) * 2);
                if (it.ordered) {
                    numbers[d] += 1;
                    try w.print("{d}. ", .{numbers[d]});
                } else try w.writeAll("- ");
                try w.writeAll(it.text);
            },
            .code => |c| try w.print("```{s}\n{s}\n```", .{ c.lang, c.text }),
            .image => |img| {
                try w.print("![{s}]({s}", .{ img.alt, img.src });
                if (img.attrs.len > 0) try w.print(" {s}", .{img.attrs});
                try w.writeByte(')');
            },
            .divider => try w.writeAll("---"),
            .raw => |t| try w.writeAll(t),
        }
    }
    try w.writeByte('\n');
}

fn prefixed(w: *Writer, prefix: []const u8, text: []const u8) !void {
    var it = std.mem.splitScalar(u8, text, '\n');
    var first = true;
    while (it.next()) |line| : (first = false) {
        if (!first) try w.writeByte('\n');
        try w.print("{s}{s}", .{ prefix, line });
    }
}

/// Maps an image `src` from the document to one the browser can load.
pub const ResolveSrc = *const fn (src: []const u8, buf: []u8) []const u8;

pub fn identity(src: []const u8, _: []u8) []const u8 {
    return src;
}

/// The editor's HTML for `blocks`; `Editor` reads the same shapes back.
pub fn writeHtml(w: *Writer, blocks: []const Block, resolve: ResolveSrc) Writer.Error!void {
    var open: [8]bool = undefined; // list kind per open depth: true = ordered
    var depth: usize = 0; // open lists
    for (blocks) |block| {
        const want: usize = if (block == .item) @as(usize, @min(block.item.depth, open.len - 1)) + 1 else 0;
        while (depth > want or (depth == want and depth > 0 and open[depth - 1] != block.item.ordered)) {
            depth -= 1;
            try w.writeAll(if (open[depth]) "</li></ol>" else "</li></ul>");
        }
        if (block == .item and depth == want) try w.writeAll("</li>");
        while (depth < want) : (depth += 1) {
            open[depth] = block.item.ordered;
            try w.writeAll(if (block.item.ordered) "<ol>" else "<ul>");
        }

        switch (block) {
            .paragraph => |t| try tagged(w, "p", t),
            .heading => |h| {
                try w.print("<h{d}>", .{h.level});
                try writeInline(w, h.text);
                try w.print("</h{d}>", .{h.level});
            },
            .quote => |t| try tagged(w, "blockquote", t),
            .callout => |c| {
                try w.writeAll("<blockquote class=\"ed-callout\" data-kind=\"");
                try escape(w, c.kind);
                try w.writeAll("\">");
                try writeInline(w, c.text);
                try w.writeAll("</blockquote>");
            },
            .item => |it| {
                try w.writeAll("<li>");
                try writeInline(w, it.text);
            },
            .code => |c| {
                try w.writeAll("<pre data-lang=\"");
                try escape(w, c.lang);
                try w.writeAll("\"><code>");
                try escape(w, c.text);
                try w.writeAll("\n</code></pre>");
            },
            .image => |img| {
                var buf: [2048]u8 = undefined;
                try w.writeAll("<figure contenteditable=\"false\" data-src=\"");
                try escape(w, img.src);
                try w.writeAll("\" data-attrs=\"");
                try escape(w, img.attrs);
                try w.writeAll("\"><img src=\"");
                try escape(w, resolve(img.src, &buf));
                try w.writeAll("\" alt=\"");
                try escape(w, img.alt);
                try w.writeAll("\"></figure>");
            },
            .divider => try w.writeAll("<hr>"),
            .raw => |t| {
                try w.writeAll("<pre class=\"ed-raw\"><code>");
                try escape(w, t);
                try w.writeAll("\n</code></pre>");
            },
        }
    }
    while (depth > 0) {
        depth -= 1;
        try w.writeAll(if (open[depth]) "</li></ol>" else "</li></ul>");
    }
    if (blocks.len == 0 or blocks[blocks.len - 1] != .paragraph) try w.writeAll("<p><br></p>");
}

fn tagged(w: *Writer, comptime tag: []const u8, text: []const u8) !void {
    try w.writeAll("<" ++ tag ++ ">");
    try writeInline(w, text);
    if (text.len == 0) try w.writeAll("<br>");
    try w.writeAll("</" ++ tag ++ ">");
}

/// Inline markdown to HTML: emphasis, code, strikethrough, links and images.
pub fn writeInline(w: *Writer, text: []const u8) Writer.Error!void {
    var i: usize = 0;
    while (i < text.len) {
        const c = text[i];
        if (c == '\\' and i + 1 < text.len and isPunct(text[i + 1])) {
            try escape(w, text[i + 1 .. i + 2]);
            i += 2;
            continue;
        }
        if (c == '\n') {
            try w.writeAll("<br>");
            i += 1;
            continue;
        }
        if (c == '`') if (std.mem.indexOfScalarPos(u8, text, i + 1, '`')) |end| {
            try w.writeAll("<code>");
            try escape(w, text[i + 1 .. end]);
            try w.writeAll("</code>");
            i = end + 1;
            continue;
        };
        if (link(text, i)) |l| {
            if (l.image) {
                try w.writeAll("<img src=\"");
                try escape(w, l.url);
                try w.writeAll("\" alt=\"");
                try escape(w, l.label);
                try w.writeAll("\">");
            } else {
                try w.writeAll("<a href=\"");
                try escape(w, l.url);
                try w.writeAll("\">");
                try writeInline(w, l.label);
                try w.writeAll("</a>");
            }
            i = l.end;
            continue;
        }
        if (delimited(text, i)) |d| {
            try w.print("<{s}>", .{d.tag});
            try writeInline(w, text[i + d.len .. d.close]);
            try w.print("</{s}>", .{d.tag});
            i = d.close + d.len;
            continue;
        }
        try escape(w, text[i .. i + 1]);
        i += 1;
    }
}

const Delimited = struct { tag: []const u8, len: usize, close: usize };

fn delimited(text: []const u8, i: usize) ?Delimited {
    const marks = [_]struct { []const u8, []const u8 }{
        .{ "**", "strong" }, .{ "__", "strong" }, .{ "~~", "s" }, .{ "*", "em" }, .{ "_", "em" },
    };
    for (marks) |m| {
        const mark, const tag = m;
        if (!std.mem.startsWith(u8, text[i..], mark)) continue;
        const start = i + mark.len;
        if (start >= text.len or text[start] == ' ') return null;
        if (mark[0] == '_' and i > 0 and std.ascii.isAlphanumeric(text[i - 1])) return null;
        var j = start;
        while (std.mem.indexOfPos(u8, text, j, mark)) |close| : (j = close + 1) {
            if (close == start or text[close - 1] == ' ') continue;
            if (mark.len == 1 and close + 1 < text.len and text[close + 1] == mark[0]) continue;
            return .{ .tag = tag, .len = mark.len, .close = close };
        }
        return null;
    }
    return null;
}

const Link = struct { image: bool, label: []const u8, url: []const u8, end: usize };

fn link(text: []const u8, i: usize) ?Link {
    const is_image = std.mem.startsWith(u8, text[i..], "![");
    if (!is_image and text[i] != '[') return null;
    const open = i + @intFromBool(is_image);
    const close = matching(text, open, '[', ']') orelse return null;
    if (close + 1 >= text.len or text[close + 1] != '(') return null;
    const end = matching(text, close + 1, '(', ')') orelse return null;
    const target = text[close + 2 .. end];
    const url = target[0 .. std.mem.indexOfAny(u8, target, " \t") orelse target.len];
    return .{ .image = is_image, .label = text[open + 1 .. close], .url = url, .end = end + 1 };
}

fn matching(text: []const u8, open: usize, a: u8, b: u8) ?usize {
    var depth: usize = 0;
    for (text[open..], open..) |c, j| {
        if (c == a) depth += 1;
        if (c == b) {
            depth -= 1;
            if (depth == 0) return j;
        }
    }
    return null;
}

fn isPunct(c: u8) bool {
    return std.ascii.isPrint(c) and !std.ascii.isAlphanumeric(c) and c != ' ';
}

pub fn escape(w: *Writer, text: []const u8) Writer.Error!void {
    var start: usize = 0;
    for (text, 0..) |c, i| {
        const entity = switch (c) {
            '&' => "&amp;",
            '<' => "&lt;",
            '>' => "&gt;",
            '"' => "&quot;",
            else => continue,
        };
        try w.writeAll(text[start..i]);
        try w.writeAll(entity);
        start = i + 1;
    }
    try w.writeAll(text[start..]);
}

/// Escapes characters that would otherwise start inline markdown.
pub fn writeLiteral(w: *Writer, text: []const u8) Writer.Error!void {
    for (text, 0..) |c, i| {
        const special = switch (c) {
            '\\', '*', '`', '[', ']', '~' => true,
            '_' => (i == 0 or !std.ascii.isAlphanumeric(text[i - 1])) or
                (i + 1 == text.len or !std.ascii.isAlphanumeric(text[i + 1])),
            else => false,
        };
        if (special) try w.writeByte('\\');
        try w.writeByte(c);
    }
}

/// Words in prose, skipping markdown syntax, code and images.
pub fn wordCount(blocks: []const Block) usize {
    var n: usize = 0;
    for (blocks) |b| {
        const text = switch (b) {
            .paragraph, .quote => |t| t,
            .heading => |h| h.text,
            .callout => |c| c.text,
            .item => |it| it.text,
            else => continue,
        };
        var words = std.mem.tokenizeAny(u8, text, " \t\n");
        while (words.next()) |word| {
            for (word) |c| if (std.ascii.isAlphanumeric(c) or c >= 0x80) {
                n += 1;
                break;
            };
        }
    }
    return n;
}

const Lines = struct {
    src: []const u8,
    pos: usize = 0,

    fn peek(l: Lines) ?[]const u8 {
        if (l.pos >= l.src.len) return null;
        const end = std.mem.indexOfScalarPos(u8, l.src, l.pos, '\n') orelse l.src.len;
        return l.src[l.pos..end];
    }

    fn next(l: *Lines) ?[]const u8 {
        const line = l.peek() orelse return null;
        l.pos = @min(l.src.len, l.pos + line.len + 1);
        return line;
    }

    /// Consecutive lines from the current one until `stop` matches a later line.
    fn takeUntil(l: *Lines, comptime stop: fn ([]const u8) bool) []const u8 {
        const start = l.pos;
        var end = l.pos;
        _ = l.next();
        end = l.pos;
        while (l.peek()) |line| {
            if (stop(line)) break;
            _ = l.next();
            end = l.pos;
        }
        return std.mem.trimEnd(u8, l.src[start..end], " \t\r\n");
    }
};

fn isBlank(line: []const u8) bool {
    return std.mem.trim(u8, line, " \t\r").len == 0;
}

fn endsParagraph(line: []const u8) bool {
    const t = std.mem.trim(u8, line, " \t\r");
    return t.len == 0 or t[0] == '>' or fence(t) != null or heading(t) != null or
        isRule(t) or listItem(line) != null or image(t) != null or isRawStart(t);
}

const Fence = struct { marker: []const u8, lang: []const u8 };

fn fence(t: []const u8) ?Fence {
    inline for (.{ "```", "~~~" }) |marker| {
        if (std.mem.startsWith(u8, t, marker)) return .{ .marker = marker, .lang = std.mem.trim(u8, t[3..], " \t") };
    }
    return null;
}

fn heading(t: []const u8) ?@FieldType(Block, "heading") {
    const level = std.mem.indexOfNone(u8, t, "#") orelse return null;
    if (level == 0 or level > 6 or t[level] != ' ') return null;
    return .{ .level = @intCast(level), .text = std.mem.trim(u8, t[level..], " \t") };
}

fn isRule(t: []const u8) bool {
    if (t.len < 3) return false;
    const c = t[0];
    if (c != '-' and c != '*' and c != '_') return false;
    for (t) |x| if (x != c and x != ' ') return false;
    return true;
}

fn listItem(line: []const u8) ?@FieldType(Block, "item") {
    const indent = std.mem.indexOfNone(u8, line, " \t") orelse return null;
    const t = std.mem.trimEnd(u8, line[indent..], "\r");
    const depth: u8 = @intCast(@min(indent / 2, 7));
    if (t.len >= 2 and (t[0] == '-' or t[0] == '*' or t[0] == '+') and t[1] == ' ')
        return .{ .ordered = false, .depth = depth, .text = std.mem.trim(u8, t[2..], " \t") };
    const digits = std.mem.indexOfNone(u8, t, "0123456789") orelse return null;
    if (digits == 0 or digits + 1 >= t.len or (t[digits] != '.' and t[digits] != ')') or t[digits + 1] != ' ') return null;
    return .{ .ordered = true, .depth = depth, .text = std.mem.trim(u8, t[digits + 2 ..], " \t") };
}

fn image(t: []const u8) ?@FieldType(Block, "image") {
    const l = link(t, 0) orelse return null;
    if (!l.image or l.end != t.len) return null;
    const target = t[l.label.len + 4 .. t.len - 1];
    return .{ .src = l.url, .alt = l.label, .attrs = std.mem.trim(u8, target[l.url.len..], " \t") };
}

fn isRawStart(t: []const u8) bool {
    return t[0] == '|' or t[0] == '<' or std.mem.startsWith(u8, t, "%[") or
        std.mem.startsWith(u8, t, "[^") or std.mem.startsWith(u8, t, "$$");
}

const testing = std.testing;

fn expectRoundTrip(md: []const u8) !void {
    const blocks = try parse(testing.allocator, md);
    defer freeParsed(blocks);
    const out = try serialize(testing.allocator, blocks);
    defer testing.allocator.free(out);
    try testing.expectEqualStrings(md, out);
}

fn freeParsed(blocks: []Block) void {
    for (blocks) |b| switch (b) {
        .quote => |t| testing.allocator.free(t),
        .callout => |c| testing.allocator.free(c.text),
        else => {},
    };
    testing.allocator.free(blocks);
}

test "round trips the blocks it models" {
    try expectRoundTrip(
        \\### Sikkim
        \\
        \\![](/blog/images/india/group.webp align="center")
        \\
        \\This was my **first** tour, see [MG Marg](https://example.com).
        \\Second line.
        \\
        \\- one
        \\  - nested
        \\- two
        \\
        \\1. first
        \\2. second
        \\
        \\> quoted
        \\> twice
        \\
        \\> [!NOTE]
        \\> careful
        \\
        \\```zig
        \\const x = 1;
        \\
        \\const y = 2;
        \\```
        \\
        \\---
        \\
        \\| a | b |
        \\| - | - |
        \\
    );
}

test "paragraphs that look like blocks are escaped" {
    const out = try serialize(testing.allocator, &.{ .{ .paragraph = "- not a list" }, .{ .paragraph = "# nor a heading" } });
    defer testing.allocator.free(out);
    try testing.expectEqualStrings("\\- not a list\n\n\\# nor a heading\n", out);
}

test "parses block kinds" {
    const blocks = try parse(testing.allocator, "# Title\n\n%[https://youtu.be/x]\n\n* a\n");
    defer freeParsed(blocks);
    try testing.expectEqual(@as(u3, 1), blocks[0].heading.level);
    try testing.expectEqualStrings("%[https://youtu.be/x]", blocks[1].raw);
    try testing.expectEqualStrings("a", blocks[2].item.text);
}

test "inline markdown to html" {
    var out: Writer.Allocating = .init(testing.allocator);
    defer out.deinit();
    try writeInline(&out.writer, "a **b _c_** `<x>` [l](u \"t\") ~~s~~ snake_case\\*");
    try testing.expectEqualStrings(
        "a <strong>b <em>c</em></strong> <code>&lt;x&gt;</code> <a href=\"u\">l</a> <s>s</s> snake_case*",
        out.written(),
    );
}

test "html nests lists" {
    var out: Writer.Allocating = .init(testing.allocator);
    defer out.deinit();
    try writeHtml(&out.writer, &.{
        .{ .item = .{ .ordered = false, .depth = 0, .text = "a" } },
        .{ .item = .{ .ordered = false, .depth = 1, .text = "b" } },
        .{ .item = .{ .ordered = false, .depth = 0, .text = "c" } },
        .{ .paragraph = "p" },
    }, identity);
    try testing.expectEqualStrings("<ul><li>a<ul><li>b</li></ul></li><li>c</li></ul><p>p</p>", out.written());
}

test "literal text is escaped" {
    var out: Writer.Allocating = .init(testing.allocator);
    defer out.deinit();
    try writeLiteral(&out.writer, "2*3 snake_case _x_");
    try testing.expectEqualStrings("2\\*3 snake_case \\_x\\_", out.written());
}

test "word count skips code" {
    try testing.expectEqual(@as(usize, 3), wordCount(&.{
        .{ .paragraph = "two words" },
        .{ .code = .{ .lang = "", .text = "not counted" } },
        .{ .heading = .{ .level = 2, .text = "one" } },
    }));
}
