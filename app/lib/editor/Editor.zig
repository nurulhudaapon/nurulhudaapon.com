//! A WYSIWYG markdown editor on a contenteditable element: "/" commands,
//! markdown shortcuts as you type, markdown paste, and image upload with
//! in-browser resizing. Browser only; `markdown.zig` is the platform-free half.
const Editor = @This();

const std = @import("std");
const zx = @import("zx");
const md = @import("markdown.zig");

const web = zx.client.web;
const js = zx.client.js;
const Allocator = std.mem.Allocator;
const Writer = std.Io.Writer;

gpa: Allocator,
/// Ours, inside the caller's host element, so re-rendering the host keeps it.
frame: web.HTMLElement,
/// The contenteditable surface.
root: web.HTMLElement,
/// Language of the code block holding the caret.
lang: web.HTMLSelectElement,
lang_target: ?web.Element = null,
/// Formatting for selected text, or actions for the selected image.
bar: web.HTMLElement,
/// The image clicked last; Backspace or Delete removes it.
selected: ?web.Element = null,
opts: Options,
menu: Menu,
listeners: [9]js.Callback = undefined,

pub const Options = struct {
    ctx: ?*anyopaque = null,
    /// After every edit; read the document with `markdown`.
    on_change: ?*const fn (ctx: ?*anyopaque, editor: *Editor) void = null,
    /// Stores a picked, pasted or dropped image; returns its `src`, or null on failure.
    upload: ?*const fn (ctx: ?*anyopaque, image: Image) ?[]const u8 = null,
    resolve_src: md.ResolveSrc = md.identity,
    placeholder: []const u8 = "Write, or press / for commands…",
    image: ImageOptions = .{},
    /// Offered for code blocks, besides plain text.
    languages: []const []const u8 = &.{
        "bash", "c", "cpp", "css", "go", "html", "java", "javascript", "json", "markdown",
        "python", "rust", "sql", "toml", "typescript", "yaml", "zig",
    },
};

pub const ImageOptions = struct {
    /// Wider images are scaled down before upload.
    max_width: u32 = 1600,
    /// Re-encoded to this type; GIF and SVG are kept as they are.
    mime: []const u8 = "image/webp",
    quality: f64 = 0.85,
    /// Encodes the resized pixels to `mime`, e.g. with libwebp in a worker; the
    /// browser's canvas encoder is used without one.
    encode: ?*const fn (gpa: Allocator, pixels: Pixels) anyerror![]u8 = null,
};

pub const Pixels = struct {
    /// 8-bit RGBA, row by row.
    rgba: []const u8,
    width: u32,
    height: u32,
    /// 0–1, as `ImageOptions.quality`.
    quality: f64,
};

pub const Image = struct {
    name: []const u8,
    mime: []const u8,
    bytes: []const u8,
};

pub const Command = enum { image, code, callout, paragraph, h1, h2, h3, bullet, ordered, quote, divider };

const Item = struct { cmd: Command, label: []const u8, icon: []const u8, hint: []const u8 = "", suggested: bool = false };

const items = [_]Item{
    .{ .cmd = .image, .label = "Image", .icon = "▣", .suggested = true },
    .{ .cmd = .code, .label = "Code block", .icon = "</>", .hint = "```", .suggested = true },
    .{ .cmd = .callout, .label = "Callout", .icon = "!", .suggested = true },
    .{ .cmd = .paragraph, .label = "Text", .icon = "T" },
    .{ .cmd = .h1, .label = "Heading 1", .icon = "H1", .hint = "#" },
    .{ .cmd = .h2, .label = "Heading 2", .icon = "H2", .hint = "##" },
    .{ .cmd = .h3, .label = "Heading 3", .icon = "H3", .hint = "###" },
    .{ .cmd = .bullet, .label = "Bullet list", .icon = "•", .hint = "-" },
    .{ .cmd = .ordered, .label = "Numbered list", .icon = "1.", .hint = "1." },
    .{ .cmd = .quote, .label = "Quote", .icon = "❝", .hint = ">" },
    .{ .cmd = .divider, .label = "Divider", .icon = "—", .hint = "---" },
};

/// Shortcuts typed at the start of an empty block.
const shortcuts = [_]struct { []const u8, Command }{
    .{ "# ", .h1 },     .{ "## ", .h2 },     .{ "### ", .h3 }, .{ "- ", .bullet }, .{ "* ", .bullet },
    .{ "1. ", .ordered }, .{ "> ", .quote }, .{ "```", .code }, .{ "---", .divider },
};

pub fn mount(gpa: Allocator, host: web.Element, markdown_src: []const u8, opts: Options) !*Editor {
    const doc = web.document();
    defer doc.deinit();
    const frame = doc.createElement("div", null).as(web.HTMLElement);
    frame.setClassName("ed-frame");
    const root = doc.createElement("div", null).as(web.HTMLElement);
    root.setClassName("ed-root");
    root.setAttribute("contenteditable", "true");
    root.setAttribute("data-placeholder", opts.placeholder);
    const lang = doc.createElement("select", null).as(web.HTMLSelectElement);
    lang.setClassName("ed-lang");
    lang.setAttribute("aria-label", "Code language");
    lang.setHidden(true);
    const bar = doc.createElement("div", null).as(web.HTMLElement);
    bar.setClassName("ed-bar");
    bar.setAttribute("role", "toolbar");
    bar.setHidden(true);
    _ = frame.appendChild(root);
    _ = frame.appendChild(lang);
    _ = frame.appendChild(bar);
    _ = host.appendChild(frame);

    const e = try gpa.create(Editor);
    errdefer gpa.destroy(e);
    e.* = .{ .gpa = gpa, .frame = frame, .root = root, .lang = lang, .bar = bar, .opts = opts, .menu = .init() };
    try e.fillLanguages();
    try e.setMarkdown(markdown_src);
    _ = doc.execCommand("defaultParagraphSeparator", false, "p");

    const on_root = .{
        .{ "input", onInput }, .{ "keydown", onKeydown }, .{ "paste", onPaste }, .{ "drop", onDrop },
    };
    inline for (on_root, 0..) |l, i| {
        e.listeners[i] = .bind(e, l[1], .{});
        root.addEventListener(l[0], e.listeners[i], null);
    }
    e.listeners[4] = .bind(e, onMenuPointer, .{});
    e.menu.el.addEventListener("mousedown", e.listeners[4], null);
    e.listeners[5] = .bind(e, onLanguage, .{});
    lang.addEventListener("change", e.listeners[5], null);
    e.listeners[6] = .bind(e, onSelection, .{});
    doc.addEventListener("selectionchange", e.listeners[6], null);
    e.listeners[7] = .bind(e, onBarPointer, .{});
    bar.addEventListener("mousedown", e.listeners[7], null);
    e.listeners[8] = .bind(e, onClick, .{});
    root.addEventListener("click", e.listeners[8], null);
    return e;
}

pub fn deinit(e: *Editor) void {
    const doc = web.document();
    defer doc.deinit();
    doc.removeEventListener("selectionchange", e.listeners[6], null);
    for (e.listeners) |l| l.release();
    if (e.lang_target) |t| t.deinit();
    if (e.selected) |f| f.deinit();
    e.frame.remove();
    e.menu.el.remove();
    inline for (.{ e.lang, e.bar, e.root, e.frame, e.menu.el }) |el| el.deinit();
    e.gpa.destroy(e);
}

fn fillLanguages(e: *Editor) !void {
    var html: Writer.Allocating = .init(e.gpa);
    defer html.deinit();
    try html.writer.writeAll("<option value=\"\">Plain text</option>");
    for (e.opts.languages) |l| {
        try html.writer.writeAll("<option>");
        try md.escape(&html.writer, l);
        try html.writer.writeAll("</option>");
    }
    e.lang.setInnerHTML(html.written());
}

pub fn setMarkdown(e: *Editor, src: []const u8) !void {
    var arena: std.heap.ArenaAllocator = .init(e.gpa);
    defer arena.deinit();
    var html: Writer.Allocating = .init(arena.allocator());
    try md.writeHtml(&html.writer, try md.parse(arena.allocator(), src), e.opts.resolve_src);
    e.root.setInnerHTML(html.written());
    e.syncEmpty();
}

/// The document as markdown, owned by the caller.
pub fn markdown(e: *Editor, gpa: Allocator) ![]u8 {
    var arena: std.heap.ArenaAllocator = .init(gpa);
    defer arena.deinit();
    return md.serialize(gpa, try e.blocks(arena.allocator()));
}

pub fn wordCount(e: *Editor) usize {
    var arena: std.heap.ArenaAllocator = .init(e.gpa);
    defer arena.deinit();
    return md.wordCount(e.blocks(arena.allocator()) catch return 0);
}

pub fn focus(e: *Editor) void {
    e.root.focus(null);
}

/// Applies `cmd` to the block holding the caret, as the "/" menu does.
pub fn run(e: *Editor, cmd: Command) void {
    defer e.changed();
    if (template(cmd)) |html| if (e.currentBlock()) |block| {
        defer block.deinit();
        var buf: [8]u8 = undefined;
        // Built directly: execCommand nests lists inside the paragraph.
        if (plainBlockText(block, &buf)) |text| if (text.len == 0) return e.insertBlocks(block, html, true);
    };
    const doc = web.document();
    defer doc.deinit();
    switch (cmd) {
        .paragraph => formatBlock(doc, "p"),
        .h1 => formatBlock(doc, "h1"),
        .h2 => formatBlock(doc, "h2"),
        .h3 => formatBlock(doc, "h3"),
        .quote => formatBlock(doc, "blockquote"),
        .bullet => _ = doc.execCommand("insertUnorderedList", false, null),
        .ordered => _ = doc.execCommand("insertOrderedList", false, null),
        .callout, .code => {
            if (cmd == .code) formatBlock(doc, "pre") else formatBlock(doc, "blockquote");
            const block = e.currentBlock() orelse return;
            defer block.deinit();
            if (cmd == .code) block.setAttribute("data-lang", "") else {
                block.setClassName("ed-callout");
                block.setAttribute("data-kind", "NOTE");
            }
        },
        .divider => {
            _ = doc.execCommand("insertHorizontalRule", false, null);
            e.ensureTrailingParagraph();
        },
        .image => e.pickImage(),
    }
}

fn template(cmd: Command) ?[]const u8 {
    return switch (cmd) {
        .bullet => "<ul><li><br></li></ul>",
        .ordered => "<ol><li><br></li></ol>",
        .code => "<pre data-lang=\"\"><br></pre>",
        .callout => "<blockquote class=\"ed-callout\" data-kind=\"NOTE\"><br></blockquote>",
        .divider => "<hr><p><br></p>",
        else => null,
    };
}

/// Inserts `html` after `block` (or in its place) with the caret at the end of it.
fn insertBlocks(e: *Editor, block: web.Element, html: []const u8, replace: bool) void {
    const marker = block.nextElementSibling();
    defer if (marker) |m| m.deinit();
    block.insertAdjacentHTML("afterend", html);
    const last = if (marker) |m| m.previousElementSibling() else e.root.lastElementChild();
    if (replace) block.remove();
    const el = last orelse return;
    defer el.deinit();
    caretAtEnd(el);
}

fn caretAtEnd(el: web.Element) void {
    var target = el;
    while (target.lastElementChild()) |child| {
        if (tagIs(child, "BR")) {
            child.deinit();
            break;
        }
        if (!target.isSameNode(el)) target.deinit();
        target = child;
    }
    defer if (!target.isSameNode(el)) target.deinit();
    const doc = web.document();
    defer doc.deinit();
    const range = doc.createRange();
    defer range.deinit();
    range.selectNodeContents(target);
    range.collapse(false);
    const sel = web.window().getSelection() orelse return;
    defer sel.deinit();
    sel.removeAllRanges();
    sel.addRange(range);
}

fn formatBlock(doc: web.Document, comptime tag: []const u8) void {
    _ = doc.execCommand("formatBlock", false, "<" ++ tag ++ ">");
}

fn changed(e: *Editor) void {
    e.syncEmpty();
    if (e.opts.on_change) |f| f(e.opts.ctx, e);
}

fn syncEmpty(e: *Editor) void {
    const text = (e.root.textContent(e.gpa) catch null) orelse "";
    defer e.gpa.free(text);
    const media = e.root.querySelector("figure,hr");
    defer if (media) |el| el.deinit();
    const empty = text.len == 0 and e.root.childElementCount() <= 1 and media == null;
    _ = e.root.classList().toggle("ed-empty", empty);
}

// --- Events --- //

fn onInput(e: *Editor, _: []const js.Value) void {
    defer e.changed();
    inlineShortcut();
    const block = e.currentBlock() orelse return e.menu.close();
    defer block.deinit();
    var buf: [64]u8 = undefined;
    const text = plainBlockText(block, &buf) orelse return e.menu.close();

    for (shortcuts) |s| if (std.mem.eql(u8, text, s[0])) {
        e.menu.close();
        clear(block);
        return e.run(s[1]);
    };
    if (text.len > 0 and text[0] == '/' and std.mem.indexOfScalar(u8, text, ' ') == null) {
        e.menu.show(text[1..], block);
    } else e.menu.close();
}

/// `**bold**`, `*italic*`, `` `code` `` and `~~strike~~` typed before the caret become formatting.
fn inlineShortcut() void {
    const sel = web.window().getSelection() orelse return;
    defer sel.deinit();
    const node = sel.anchorNode() orelse return;
    defer node.deinit();
    if (node.nodeType() != 3) return;
    var buf: [512]u8 = undefined;
    var fba: std.heap.FixedBufferAllocator = .init(&buf);
    const text = (node.nodeValue(fba.allocator()) catch return) orelse return;
    const end = utf16To8(text, sel.anchorOffset()) orelse return;
    const before = text[0..end];

    const marks = [_]struct { []const u8, []const u8 }{ .{ "**", "strong" }, .{ "~~", "s" }, .{ "`", "code" }, .{ "*", "em" }, .{ "_", "em" } };
    for (marks) |m| {
        const mark, const tag = m;
        if (!std.mem.endsWith(u8, before, mark) or before.len <= mark.len * 2) continue;
        const inner_end = before.len - mark.len;
        const open = std.mem.lastIndexOf(u8, before[0..inner_end], mark) orelse continue;
        const inner = before[open + mark.len .. inner_end];
        if (inner.len == 0 or inner[0] == ' ' or inner[inner.len - 1] == ' ') continue;
        if (mark.len == 1 and open > 0 and before[open - 1] == mark[0]) continue;

        const doc = web.document();
        defer doc.deinit();
        const range = doc.createRange();
        defer range.deinit();
        range.setStart(node, utf8To16(text[0..open]));
        range.setEnd(node, utf8To16(before));
        sel.removeAllRanges();
        sel.addRange(range);
        var html: [600]u8 = undefined;
        var w: Writer = .fixed(&html);
        w.print("<{s}>", .{tag}) catch return;
        md.escape(&w, inner) catch return;
        w.print("</{s}>", .{tag}) catch return;
        w.writeAll("\u{200B}") catch return; // keeps the caret outside the mark
        _ = doc.execCommand("insertHTML", false, w.buffered());
        return;
    }
}

/// DOM offsets count UTF-16 code units.
fn utf16To8(text: []const u8, units: u32) ?usize {
    var n: u32 = 0;
    var i: usize = 0;
    while (i < text.len and n < units) {
        const len = std.unicode.utf8ByteSequenceLength(text[i]) catch return null;
        n += if (len == 4) 2 else 1;
        i += len;
    }
    return if (n == units) i else null;
}

fn utf8To16(text: []const u8) u32 {
    var n: u32 = 0;
    var i: usize = 0;
    while (i < text.len) {
        const len = std.unicode.utf8ByteSequenceLength(text[i]) catch 1;
        n += if (len == 4) 2 else 1;
        i += len;
    }
    return n;
}

fn onKeydown(e: *Editor, args: []const js.Value) void {
    const ev: web.KeyboardEvent = .{ .h = args[0] };
    var buf: [32]u8 = undefined;
    var fba: std.heap.FixedBufferAllocator = .init(&buf);
    const key = ev.key(fba.allocator()) catch return;
    const mod = ev.metaKey() or ev.ctrlKey();

    if (e.selected != null) {
        if (eql(key, "Backspace") or eql(key, "Delete")) {
            ev.preventDefault();
            return e.deleteSelected();
        }
        e.select(null);
        if (eql(key, "Escape")) return;
    }

    if (e.menu.open) {
        const handled = if (eql(key, "ArrowDown")) e.menu.move(1) else if (eql(key, "ArrowUp")) e.menu.move(-1) else if (eql(key, "Enter") or eql(key, "Tab")) blk: {
            if (e.menu.selected()) |cmd| e.choose(cmd);
            break :blk true;
        } else if (eql(key, "Escape")) blk: {
            e.menu.close();
            break :blk true;
        } else false;
        if (handled) ev.preventDefault();
        return;
    }

    if (mod and eql(key, "k")) {
        ev.preventDefault();
        return e.promptLink();
    }

    const block = e.currentBlock() orelse return;
    defer block.deinit();
    if (!tagIs(block, "PRE")) return;
    const doc = web.document();
    defer doc.deinit();
    if ((mod and eql(key, "Enter")) or eql(key, "Escape")) {
        ev.preventDefault();
        e.exitBlock(block);
    } else if (eql(key, "Enter")) {
        ev.preventDefault();
        _ = doc.execCommand("insertText", false, "\n");
    } else if (eql(key, "Tab")) {
        ev.preventDefault();
        _ = doc.execCommand("insertText", false, "  ");
    }
}

fn onPaste(e: *Editor, args: []const js.Value) void {
    const ev: web.ClipboardEvent = .{ .h = args[0] };
    const data = ev.clipboardData() orelse return;
    defer data.deinit();
    ev.preventDefault();
    if (e.uploadFiles(data.files())) return;

    var arena: std.heap.ArenaAllocator = .init(e.gpa);
    defer arena.deinit();
    const text = data.getData(arena.allocator(), "text/plain") catch return;
    e.insertMarkdown(arena.allocator(), text);
}

fn onDrop(e: *Editor, args: []const js.Value) void {
    const ev: web.DragEvent = .{ .h = args[0] };
    const data = ev.dataTransfer() orelse return;
    defer data.deinit();
    if (data.files().length() == 0) return;
    ev.preventDefault();
    _ = e.uploadFiles(data.files());
}

fn onMenuPointer(e: *Editor, args: []const js.Value) void {
    const ev: web.Event = .{ .h = args[0] };
    ev.preventDefault(); // keeps the caret in the editor
    const target = ev.target() orelse return;
    defer target.deinit();
    const item = target.as(web.Element).closest("[data-cmd]") orelse return;
    defer item.deinit();
    var buf: [16]u8 = undefined;
    var fba: std.heap.FixedBufferAllocator = .init(&buf);
    const name = (item.getAttribute(fba.allocator(), "data-cmd") catch return) orelse return;
    e.choose(std.meta.stringToEnum(Command, name) orelse return);
}

fn onSelection(e: *Editor, _: []const js.Value) void {
    e.syncLanguage();
    e.syncBar();
}

/// Shows the language picker over the code block holding the caret.
fn syncLanguage(e: *Editor) void {
    const block = e.currentBlock();
    const code = if (block) |b| tagIs(b, "PRE") and !b.classList().contains("ed-raw") else false;
    if (e.lang_target) |t| t.deinit();
    e.lang_target = if (code) block else null;
    if (!code) {
        if (block) |b| b.deinit();
        return e.lang.setHidden(true);
    }
    const pre = block.?;
    var buf: [64]u8 = undefined;
    var fba: std.heap.FixedBufferAllocator = .init(&buf);
    e.lang.setValue((pre.getAttribute(fba.allocator(), "data-lang") catch null) orelse "");
    const style = e.lang.style();
    defer style.deinit();
    var px: [32]u8 = undefined;
    style.setProperty("top", std.fmt.bufPrint(&px, "{d}px", .{pre.as(web.HTMLElement).offsetTop() + 8}) catch return, null);
    e.lang.setHidden(false);
}

const trash_icon =
    \\<svg width="14" height="14" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><path d="M3 6h18"/><path d="M19 6v14a2 2 0 0 1-2 2H7a2 2 0 0 1-2-2V6"/><path d="M8 6V4a2 2 0 0 1 2-2h4a2 2 0 0 1 2 2v2"/></svg>
;

const Act = enum { bold, italic, strike, code, link, h2, h3, quote, delete };

const text_acts = [_]struct { Act, []const u8, []const u8 }{
    .{ .bold, "<b>B</b>", "Bold (⌘B)" },
    .{ .italic, "<i>I</i>", "Italic (⌘I)" },
    .{ .strike, "<s>S</s>", "Strikethrough" },
    .{ .code, "<code>&lt;/&gt;</code>", "Inline code" },
    .{ .link, "Link", "Link (⌘K)" },
    .{ .h2, "H2", "Heading 2" },
    .{ .h3, "H3", "Heading 3" },
    .{ .quote, "❝", "Quote" },
};

/// The formatting bar over selected text; the image bar stays while an image is selected.
fn syncBar(e: *Editor) void {
    if (e.selected != null) return;
    const sel = web.window().getSelection() orelse return e.bar.setHidden(true);
    defer sel.deinit();
    const block = e.currentBlock();
    defer if (block) |b| b.deinit();
    const in_text = if (block) |b| !tagIs(b, "PRE") else false;
    if (sel.isCollapsed() or sel.rangeCount() == 0 or !in_text) return e.bar.setHidden(true);

    const doc = web.document();
    defer doc.deinit();
    var buf: [1024]u8 = undefined;
    var w: Writer = .fixed(&buf);
    for (text_acts, 0..) |a, i| {
        const pressed = switch (a[0]) {
            .bold => doc.queryCommandState("bold"),
            .italic => doc.queryCommandState("italic"),
            .strike => doc.queryCommandState("strikeThrough"),
            else => false,
        };
        if (i == 5) w.writeAll("<span class=\"ed-bar-sep\"></span>") catch return;
        w.print("<button type=\"button\" data-act=\"{t}\" title=\"{s}\" aria-pressed=\"{}\">{s}</button>", .{ a[0], a[2], pressed, a[1] }) catch return;
    }
    e.bar.setAttribute("data-mode", "text");
    e.bar.setInnerHTML(w.buffered());

    const range = sel.getRangeAt(0);
    defer range.deinit();
    const rect = range.getBoundingClientRect();
    defer rect.deinit();
    e.placeBar(rect.x() + rect.width() / 2, rect.y());
}

/// Positions the bar at viewport point (`x`, `y`); CSS centers it above.
fn placeBar(e: *Editor, x: f64, y: f64) void {
    const frame = e.frame.getBoundingClientRect();
    defer frame.deinit();
    const style = e.bar.style();
    defer style.deinit();
    var px: [32]u8 = undefined;
    style.setProperty("left", std.fmt.bufPrint(&px, "{d}px", .{x - frame.x()}) catch return, null);
    style.setProperty("top", std.fmt.bufPrint(&px, "{d}px", .{y - frame.y()}) catch return, null);
    e.bar.setHidden(false);
}

/// Selects the image under the pointer, or clears the selection.
fn onClick(e: *Editor, args: []const js.Value) void {
    const ev: web.Event = .{ .h = args[0] };
    const target = ev.target() orelse return;
    defer target.deinit();
    e.select(target.as(web.Element).closest(".ed-root > figure"));
}

fn select(e: *Editor, figure: ?web.Element) void {
    const had = e.selected;
    if (had) |f| {
        f.classList().remove(.{"ed-selected"});
        f.deinit();
    }
    e.selected = figure;
    const f = figure orelse {
        if (had != null) e.bar.setHidden(true);
        return;
    };
    f.classList().add(.{"ed-selected"});
    e.bar.setAttribute("data-mode", "image");
    e.bar.setInnerHTML("<button type=\"button\" data-act=\"delete\" title=\"Delete image (⌫)\">" ++ trash_icon ++ " Delete</button>");
    const rect = f.getBoundingClientRect();
    defer rect.deinit();
    e.placeBar(rect.x() + rect.width() / 2, rect.y() + 12);
}

fn deleteSelected(e: *Editor) void {
    const figure = e.selected orelse return;
    e.selected = null;
    e.bar.setHidden(true);
    const next = figure.nextElementSibling();
    figure.remove();
    figure.deinit();
    if (next) |n| {
        defer n.deinit();
        placeCaret(n.as(web.Node));
    } else e.ensureTrailingParagraph();
    e.changed();
}

fn onBarPointer(e: *Editor, args: []const js.Value) void {
    const ev: web.Event = .{ .h = args[0] };
    ev.preventDefault(); // keeps the text selection
    const target = ev.target() orelse return;
    defer target.deinit();
    const button = target.as(web.Element).closest("[data-act]") orelse return;
    defer button.deinit();
    var buf: [16]u8 = undefined;
    var fba: std.heap.FixedBufferAllocator = .init(&buf);
    const name = (button.getAttribute(fba.allocator(), "data-act") catch return) orelse return;
    e.act(std.meta.stringToEnum(Act, name) orelse return);
}

fn act(e: *Editor, a: Act) void {
    const doc = web.document();
    defer doc.deinit();
    switch (a) {
        .bold => _ = doc.execCommand("bold", false, null),
        .italic => _ = doc.execCommand("italic", false, null),
        .strike => _ = doc.execCommand("strikeThrough", false, null),
        .code => e.wrapCode(doc),
        .link => return e.promptLink(),
        .h2 => return e.run(.h2),
        .h3 => return e.run(.h3),
        .quote => return e.run(.quote),
        .delete => return e.deleteSelected(),
    }
    e.changed();
    e.syncBar();
}

fn wrapCode(e: *Editor, doc: web.Document) void {
    const sel = web.window().getSelection() orelse return;
    defer sel.deinit();
    if (sel.rangeCount() == 0) return;
    const range = sel.getRangeAt(0);
    defer range.deinit();
    const contents = range.cloneContents();
    defer contents.deinit();
    const text = (contents.textContent(e.gpa) catch return) orelse return;
    defer e.gpa.free(text);
    var html: Writer.Allocating = .init(e.gpa);
    defer html.deinit();
    html.writer.writeAll("<code>") catch return;
    md.escape(&html.writer, text) catch return;
    html.writer.writeAll("</code>") catch return;
    _ = doc.execCommand("insertHTML", false, html.written());
}

fn onLanguage(e: *Editor, _: []const js.Value) void {
    const pre = e.lang_target orelse return;
    var buf: [64]u8 = undefined;
    var fba: std.heap.FixedBufferAllocator = .init(&buf);
    pre.setAttribute("data-lang", e.lang.value(fba.allocator()) catch return);
    e.changed();
}

fn choose(e: *Editor, cmd: Command) void {
    e.menu.close();
    const block = e.currentBlock() orelse return;
    defer block.deinit();
    clear(block);
    e.run(cmd);
}

// --- Editing helpers --- //

/// Pasted text: markdown with blocks becomes blocks, anything else is inserted as typed.
fn insertMarkdown(e: *Editor, arena: Allocator, text: []const u8) void {
    const doc = web.document();
    defer doc.deinit();
    const parsed = md.parse(arena, text) catch &.{};
    const single_line = parsed.len == 1 and parsed[0] == .paragraph and std.mem.indexOfScalar(u8, text, '\n') == null;
    const block = if (parsed.len == 0 or single_line) null else e.currentBlock();
    const at = block orelse {
        _ = doc.execCommand("insertText", false, text);
        return e.changed();
    };
    defer at.deinit();
    var html: Writer.Allocating = .init(arena);
    md.writeHtml(&html.writer, parsed, e.opts.resolve_src) catch return;
    var buf: [8]u8 = undefined;
    const empty = if (plainBlockText(at, &buf)) |t| t.len == 0 else false;
    e.insertBlocks(at, html.written(), empty);
    e.changed();
}

fn promptLink(e: *Editor) void {
    var arena: std.heap.ArenaAllocator = .init(e.gpa);
    defer arena.deinit();
    const url = (web.window().prompt(arena.allocator(), "Link URL", "https://") catch return) orelse return;
    if (url.len == 0) return;
    const doc = web.document();
    defer doc.deinit();
    _ = doc.execCommand("createLink", false, url);
    e.changed();
}

fn exitBlock(e: *Editor, block: web.Element) void {
    const p = newParagraph();
    defer p.deinit();
    _ = block.insertAdjacentElement("afterend", p);
    placeCaret(p.as(web.Node));
    e.changed();
}

fn ensureTrailingParagraph(e: *Editor) void {
    const last = e.root.lastElementChild() orelse return;
    defer last.deinit();
    if (tagIs(last, "P")) return;
    const p = newParagraph();
    defer p.deinit();
    _ = e.root.appendChild(p);
}

fn newParagraph() web.Element {
    const doc = web.document();
    defer doc.deinit();
    const p = doc.createElement("p", null);
    p.setInnerHTML("<br>");
    return p;
}

fn clear(block: web.Element) void {
    block.setInnerHTML("<br>");
    placeCaret(block.as(web.Node));
}

fn placeCaret(node: web.Node) void {
    const sel = web.window().getSelection() orelse return;
    defer sel.deinit();
    sel.collapse(node, 0);
}

/// The top-level block holding the caret; list items count as their list.
fn currentBlock(e: *Editor) ?web.Element {
    const sel = web.window().getSelection() orelse return null;
    defer sel.deinit();
    var node = sel.anchorNode() orelse return null;
    while (true) {
        const parent = node.parentNode() orelse {
            node.deinit();
            return null;
        };
        if (parent.isSameNode(e.root)) {
            parent.deinit();
            if (node.nodeType() != 1) {
                node.deinit();
                return null;
            }
            return node.as(web.Element);
        }
        node.deinit();
        node = parent;
    }
}

/// Text of a plain paragraph block, or null for other blocks and long text.
fn plainBlockText(block: web.Element, buf: []u8) ?[]const u8 {
    if (!tagIs(block, "P") and !tagIs(block, "DIV")) return null;
    var fba: std.heap.FixedBufferAllocator = .init(buf);
    const text = (block.textContent(fba.allocator()) catch return null) orelse return null;
    // A typed trailing space arrives as NBSP.
    if (std.mem.endsWith(u8, text, "\u{a0}")) {
        const end = text.len - "\u{a0}".len;
        text[end] = ' ';
        return text[0 .. end + 1];
    }
    return text;
}

fn tagIs(el: anytype, comptime tag: []const u8) bool {
    var buf: [16]u8 = undefined;
    var fba: std.heap.FixedBufferAllocator = .init(&buf);
    const name = el.as(web.Element).tagName(fba.allocator()) catch return false;
    return std.mem.eql(u8, name, tag);
}

fn eql(a: []const u8, b: []const u8) bool {
    return std.mem.eql(u8, a, b);
}

// --- Images --- //

fn pickImage(e: *Editor) void {
    const doc = web.document();
    defer doc.deinit();
    const input = doc.createElement("input", null).as(web.HTMLInputElement);
    input.setType("file");
    input.setAccept("image/*");
    const picked: js.Callback = .bind(e, onPicked, .{ .once = true });
    input.addEventListener("change", picked, null);
    input.click();
    input.deinit();
}

fn onPicked(e: *Editor, args: []const js.Value) void {
    const ev: web.Event = .{ .h = args[0] };
    const target = ev.target() orelse return;
    defer target.deinit();
    const files = target.as(web.HTMLInputElement).files() orelse return;
    defer files.deinit();
    _ = e.uploadFiles(files);
}

/// Uploads each image file at the caret; false when there were none.
fn uploadFiles(e: *Editor, files: web.FileList) bool {
    defer files.deinit();
    var any = false;
    for (0..files.length()) |i| {
        const file = files.item(@intCast(i)) orelse continue;
        defer file.deinit();
        any = e.uploadImage(file) or any;
    }
    return any;
}

fn uploadImage(e: *Editor, file: web.File) bool {
    const upload = e.opts.upload orelse return false;
    var arena: std.heap.ArenaAllocator = .init(e.gpa);
    defer arena.deinit();
    const a = arena.allocator();
    const mime = file.@"type"(a) catch return false;
    if (!std.mem.startsWith(u8, mime, "image/")) return false;

    const figure = e.insertFigure();
    defer figure.deinit();
    const image = encodeFile(a, file, e.opts.image) catch |err| {
        zx.log.warn("editor: couldn't read image: {t}", .{err});
        figure.remove();
        return true;
    };
    const src = upload(e.opts.ctx, image) orelse {
        figure.remove();
        return true;
    };

    var buf: [2048]u8 = undefined;
    var html: Writer.Allocating = .init(a);
    html.writer.writeAll("<img src=\"") catch return true;
    md.escape(&html.writer, e.opts.resolve_src(src, &buf)) catch return true;
    html.writer.writeAll("\" alt=\"\">") catch return true;
    figure.setAttribute("data-src", src);
    figure.classList().remove(.{"ed-uploading"});
    figure.setInnerHTML(html.written());
    e.changed();
    return true;
}

/// An "uploading" figure after the caret's block, replacing it when empty.
fn insertFigure(e: *Editor) web.Element {
    const doc = web.document();
    defer doc.deinit();
    const figure = doc.createElement("figure", null);
    figure.setAttribute("contenteditable", "false");
    figure.setClassName("ed-uploading");
    figure.setTextContent("Uploading…");
    if (e.currentBlock()) |block| {
        defer block.deinit();
        _ = block.insertAdjacentElement("afterend", figure);
        var buf: [8]u8 = undefined;
        const text = plainBlockText(block, &buf);
        if (text != null and text.?.len == 0) block.remove();
    } else _ = e.root.appendChild(figure);
    const after = figure.nextElementSibling();
    if (after) |el| el.deinit() else {
        const p = newParagraph();
        defer p.deinit();
        _ = figure.insertAdjacentElement("afterend", p);
    }
    return figure;
}

/// Reads an image `file`, scaled to `max_width` and re-encoded through a canvas
/// unless it's already small and in the target type (or a GIF or SVG).
pub fn encodeFile(a: Allocator, file: web.File, o: ImageOptions) !Image {
    const mime = try file.@"type"(a);
    if (!std.mem.startsWith(u8, mime, "image/")) return error.NotAnImage;
    const name = try file.name(a);
    const keep = eql(mime, "image/gif") or eql(mime, "image/svg+xml") or eql(mime, o.mime);
    if (keep and file.size() < 512 * 1024) return .{ .name = name, .mime = mime, .bytes = try bytesOf(a, file.arrayBuffer()) };

    const bitmap = try js.awaitValue(web.window().createImageBitmap(file, null).h);
    const full: web.ImageBitmap = .{ .h = bitmap };
    defer full.deinit();
    const scale = @min(1.0, @as(f64, @floatFromInt(o.max_width)) / @as(f64, @floatFromInt(@max(full.width(), 1))));
    const w = @max(1, @round(@as(f64, @floatFromInt(full.width())) * scale));
    const h = @max(1, @round(@as(f64, @floatFromInt(full.height())) * scale));

    const canvas: web.OffscreenCanvas = .new(w, h);
    defer canvas.deinit();
    const ctx: web.OffscreenCanvasRenderingContext2D = .{ .h = canvas.getContext(.@"2d", null) };
    defer ctx.deinit();
    ctx.drawImage5(full, 0, 0, w, h);

    const stem = name[0 .. std.mem.lastIndexOfScalar(u8, name, '.') orelse name.len];
    const ext = o.mime[std.mem.indexOfScalar(u8, o.mime, '/').? + 1 ..];
    const out_name = try std.fmt.allocPrint(a, "{s}.{s}", .{ stem, ext });
    if (o.encode) |encode| {
        const width: u32 = @intFromFloat(w);
        const height: u32 = @intFromFloat(h);
        const data = ctx.getImageData(0, 0, @intCast(width), @intCast(height), null);
        defer data.deinit();
        const rgba = data.data();
        defer rgba.deinit();
        const pixels: Pixels = .{ .rgba = try rgba.bytesAlloc(a), .width = width, .height = height, .quality = o.quality };
        return .{ .name = out_name, .mime = o.mime, .bytes = try encode(a, pixels) };
    }
    const blob: web.Blob = .{ .h = try js.awaitValue(canvas.convertToBlob(.{ .type = o.mime, .quality = o.quality }).h) };
    defer blob.deinit();
    return .{ .name = out_name, .mime = o.mime, .bytes = try bytesOf(a, blob.arrayBuffer()) };
}

fn bytesOf(a: Allocator, promise: web.Promise) ![]u8 {
    const buf = try js.awaitValue(promise.h);
    defer buf.deinit();
    return buf.bytesAlloc(a);
}

// --- DOM to markdown --- //

fn blocks(e: *Editor, a: Allocator) ![]md.Block {
    var out: std.ArrayList(md.Block) = .empty;
    var child = e.root.firstChild();
    while (child) |node| {
        defer node.deinit();
        try readBlock(a, &out, node, 0);
        child = node.nextSibling();
    }
    return out.items;
}

fn readBlock(a: Allocator, out: *std.ArrayList(md.Block), node: web.Node, depth: u8) !void {
    if (node.nodeType() == 3) {
        const text = try inlineText(a, node);
        if (text.len > 0) try out.append(a, .{ .paragraph = text });
        return;
    }
    if (node.nodeType() != 1) return;
    const el = node.as(web.Element);
    const tag = try el.tagName(a);

    if (tag.len == 2 and tag[0] == 'H' and tag[1] >= '1' and tag[1] <= '6') {
        return out.append(a, .{ .heading = .{ .level = @intCast(tag[1] - '0'), .text = try inlineText(a, node) } });
    }
    if (eql(tag, "UL") or eql(tag, "OL")) return readList(a, out, el, eql(tag, "OL"), depth);
    if (eql(tag, "BLOCKQUOTE")) {
        const text = try inlineText(a, node);
        if (!el.classList().contains("ed-callout")) return out.append(a, .{ .quote = text });
        const kind = (try el.getAttribute(a, "data-kind")) orelse "NOTE";
        return out.append(a, .{ .callout = .{ .kind = kind, .text = text } });
    }
    if (eql(tag, "PRE")) {
        const text = std.mem.trimEnd(u8, try el.as(web.HTMLElement).innerText(a), "\n");
        if (el.classList().contains("ed-raw")) return out.append(a, .{ .raw = text });
        return out.append(a, .{ .code = .{ .lang = (try el.getAttribute(a, "data-lang")) orelse "", .text = text } });
    }
    if (eql(tag, "FIGURE") or eql(tag, "IMG")) {
        const img = if (eql(tag, "IMG")) el else el.querySelector("img") orelse return;
        defer if (!eql(tag, "IMG")) img.deinit();
        return out.append(a, .{ .image = .{
            .src = (try el.getAttribute(a, "data-src")) orelse (try img.getAttribute(a, "src")) orelse return,
            .alt = (try img.getAttribute(a, "alt")) orelse "",
            .attrs = (try el.getAttribute(a, "data-attrs")) orelse "",
        } });
    }
    if (eql(tag, "HR")) return out.append(a, .divider);
    if (eql(tag, "BR")) return;
    if (el.querySelector(block_selector)) |inner| {
        inner.deinit();
        return readContainer(a, out, node, depth);
    }
    const text = try inlineText(a, node);
    if (text.len > 0) try out.append(a, .{ .paragraph = text });
}

/// Block children are blocks of their own; runs of inline content between them are paragraphs.
fn readContainer(a: Allocator, out: *std.ArrayList(md.Block), node: web.Node, depth: u8) !void {
    var inline_run: Writer.Allocating = .init(a);
    var child = node.firstChild();
    while (child) |c| {
        defer c.deinit();
        child = c.nextSibling();
        if (c.nodeType() == 1 and c.as(web.Element).matches(block_tags)) {
            try flushRun(a, out, &inline_run);
            try readBlock(a, out, c, depth);
        } else try writeChild(a, &inline_run.writer, c);
    }
    try flushRun(a, out, &inline_run);
}

fn flushRun(a: Allocator, out: *std.ArrayList(md.Block), pending: *Writer.Allocating) !void {
    const text = std.mem.trim(u8, pending.written(), " \n");
    if (text.len > 0) try out.append(a, .{ .paragraph = try a.dupe(u8, text) });
    pending.clearRetainingCapacity();
}

const block_tags = "p, div, h1, h2, h3, h4, h5, h6, ul, ol, pre, blockquote, figure, hr";
const block_selector = ":scope > :is(" ++ block_tags ++ ")";

fn readList(a: Allocator, out: *std.ArrayList(md.Block), list: web.Element, ordered: bool, depth: u8) !void {
    var child = list.firstElementChild();
    while (child) |li| {
        defer li.deinit();
        try out.append(a, .{ .item = .{ .ordered = ordered, .depth = depth, .text = try inlineText(a, li.as(web.Node)) } });
        const nested = li.querySelectorAll(":scope > ul, :scope > ol");
        defer nested.deinit();
        for (0..nested.length()) |i| {
            const sub = nested.item(@intCast(i)) orelse continue;
            defer sub.deinit();
            const sub_el = sub.as(web.Element);
            try readList(a, out, sub_el, tagIs(sub_el, "OL"), depth + 1);
        }
        child = li.nextElementSibling();
    }
}

fn inlineText(a: Allocator, node: web.Node) ![]const u8 {
    var w: Writer.Allocating = .init(a);
    try writeInline(a, &w.writer, node);
    return std.mem.trim(u8, w.written(), " \n");
}

fn writeInline(a: Allocator, w: *Writer, node: web.Node) anyerror!void {
    if (node.nodeType() == 3) {
        const text = (try node.nodeValue(a)) orelse return;
        const spaced = try std.mem.replaceOwned(u8, a, text, "\u{a0}", " ");
        const plain = try std.mem.replaceOwned(u8, a, spaced, "\u{200B}", "");
        return md.writeLiteral(w, plain);
    }
    var child = node.firstChild();
    while (child) |c| {
        defer c.deinit();
        try writeChild(a, w, c);
        child = c.nextSibling();
    }
}

fn writeChild(a: Allocator, w: *Writer, node: web.Node) !void {
    if (node.nodeType() != 1) return writeInline(a, w, node);
    const el = node.as(web.Element);
    const tag = try el.tagName(a);
    const marks = [_]struct { []const u8, []const u8 }{
        .{ "STRONG", "**" }, .{ "B", "**" }, .{ "EM", "*" }, .{ "I", "*" },
        .{ "S", "~~" },      .{ "DEL", "~~" }, .{ "STRIKE", "~~" },
    };
    for (marks) |m| if (eql(tag, m[0])) return wrapped(a, w, node, m[1]);

    if (eql(tag, "BR")) return w.writeByte('\n');
    if (eql(tag, "UL") or eql(tag, "OL")) return;
    if (eql(tag, "CODE")) return w.print("`{s}`", .{(try node.textContent(a)) orelse ""});
    if (eql(tag, "A")) {
        try w.writeByte('[');
        try writeInline(a, w, node);
        return w.print("]({s})", .{(try el.getAttribute(a, "href")) orelse ""});
    }
    if (eql(tag, "IMG")) {
        return w.print("![{s}]({s})", .{ (try el.getAttribute(a, "alt")) orelse "", (try el.getAttribute(a, "src")) orelse "" });
    }
    if (eql(tag, "P") or eql(tag, "DIV")) {
        if (w.end > 0 and w.buffer[w.end - 1] != '\n') try w.writeByte('\n');
    }
    try writeInline(a, w, node);
}

/// `**inner**`, with surrounding spaces moved outside the marks.
fn wrapped(a: Allocator, w: *Writer, node: web.Node, mark: []const u8) !void {
    var inner: Writer.Allocating = .init(a);
    try writeInline(a, &inner.writer, node);
    const text = inner.written();
    const trimmed = std.mem.trim(u8, text, " ");
    if (trimmed.len == 0) return w.writeAll(text);
    const lead = std.mem.indexOf(u8, text, trimmed).?;
    try w.print("{s}{s}{s}{s}{s}", .{ text[0..lead], mark, trimmed, mark, text[lead + trimmed.len ..] });
}

// --- "/" menu --- //

const Menu = struct {
    el: web.HTMLElement,
    open: bool = false,
    matches: [items.len]Command = undefined,
    count: usize = 0,
    active: usize = 0,

    fn init() Menu {
        const doc = web.document();
        defer doc.deinit();
        const el = doc.createElement("div", null).as(web.HTMLElement);
        el.setClassName("ed-menu");
        el.setAttribute("role", "listbox");
        el.setHidden(true);
        const body = doc.body() orelse return .{ .el = el };
        defer body.deinit();
        _ = body.appendChild(el);
        return .{ .el = el };
    }

    fn show(m: *Menu, query: []const u8, block: web.Element) void {
        m.count = 0;
        for (items) |it| if (fits(it.label, query)) {
            m.matches[m.count] = it.cmd;
            m.count += 1;
        };
        if (m.count == 0) return m.close();
        m.active = @min(m.active, m.count - 1);
        if (!m.open) m.active = 0;
        m.open = true;
        m.render();
        m.place(block);
    }

    fn close(m: *Menu) void {
        if (!m.open) return;
        m.open = false;
        m.el.setHidden(true);
    }

    fn move(m: *Menu, delta: i2) bool {
        m.active = @intCast(@mod(@as(isize, @intCast(m.active)) + delta, @as(isize, @intCast(m.count))));
        m.render();
        return true;
    }

    fn selected(m: Menu) ?Command {
        return if (m.count > 0) m.matches[m.active] else null;
    }

    fn render(m: *Menu) void {
        var buf: [4096]u8 = undefined;
        var w: Writer = .fixed(&buf);
        var group: ?bool = null;
        for (m.matches[0..m.count], 0..) |cmd, i| {
            const it = items[@intFromEnum(cmd)];
            if (group != it.suggested) {
                group = it.suggested;
                w.print("<div class=\"ed-menu-group\">{s}</div>", .{if (it.suggested) "Suggested" else "Basic"}) catch return;
            }
            w.print(
                "<div class=\"ed-menu-item\" role=\"option\" data-cmd=\"{t}\" aria-selected=\"{}\"><span class=\"ed-menu-icon\">{s}</span><span>{s}</span><kbd>{s}</kbd></div>",
                .{ cmd, i == m.active, it.icon, it.label, it.hint },
            ) catch return;
        }
        m.el.setInnerHTML(w.buffered());
        m.el.setHidden(false);
    }

    fn place(m: *Menu, block: web.Element) void {
        const rect = block.getBoundingClientRect();
        defer rect.deinit();
        var buf: [32]u8 = undefined;
        const style = m.el.style();
        defer style.deinit();
        style.setProperty("left", std.fmt.bufPrint(&buf, "{d}px", .{rect.x()}) catch return, null);
        style.setProperty("top", std.fmt.bufPrint(&buf, "{d}px", .{rect.y() + rect.height() + 6}) catch return, null);
    }

    fn fits(label: []const u8, query: []const u8) bool {
        if (query.len > label.len) return false;
        var words = std.mem.tokenizeScalar(u8, label, ' ');
        while (words.next()) |word| {
            if (word.len >= query.len and std.ascii.eqlIgnoreCase(word[0..query.len], query)) return true;
        }
        return std.ascii.startsWithIgnoreCase(label, query);
    }
};

comptime {
    for (items, 0..) |it, i| std.debug.assert(@intFromEnum(it.cmd) == i);
}
