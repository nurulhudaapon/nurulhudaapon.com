//! What the site serves from `zx.bucket` (R2). The git repository stays the source of truth;
//! anything missing here is read from the repository once and kept. Published posts wait
//! here (`pending/…`) until a sync commits them.
const std = @import("std");
const zx = @import("zx");
const git = @import("git.zig");
const placeholder = @import("placeholder.zig");

pub const Info = placeholder.Info;

pub const Image = struct { bytes: []const u8, mime: []const u8 };

/// `rel` is the path below the repository's `images/` directory. With `avif`,
/// an AVIF version uploaded alongside is preferred.
pub fn image(arena: std.mem.Allocator, io: std.Io, rel: []const u8, avif: bool) !Image {
    const key = try imageKey(arena, rel);
    if (avif) if (siblingKey(arena, key, ".avif")) |alt| {
        if (try zx.bucket.get(arena, alt, .{})) |obj| return .{ .bytes = obj.body, .mime = "image/avif" };
    };
    if (try zx.bucket.get(arena, key, .{})) |obj| return .{ .bytes = obj.body, .mime = obj.meta.content_type orelse mimeOf(rel) };

    const bytes = git.blogs.readFile(arena, io, key) catch |err| switch (err) {
        error.FileNotFound, error.RepositoryNotFound => return error.NotFound,
        else => return err,
    };
    const mime = mimeOf(rel);
    zx.bucket.put(arena, key, bytes, .{ .content_type = mime, .cache_control = immutable }) catch |err|
        std.log.warn("blog.store: backfill {s} failed: {any}", .{ key, err });
    return .{ .bytes = bytes, .mime = mime };
}

/// Keeps an uploaded image until its post is published; the editor shows it
/// from here meanwhile. Returns its markdown `src`, relative so the file
/// renders in the repository too.
pub fn stageImage(arena: std.mem.Allocator, slug: []const u8, name: []const u8, bytes: []const u8, info: ?Info) ![]const u8 {
    const rel = try arena.print("{s}/{s}", .{ slug, try fileName(arena, name) });
    const key = try imageKey(arena, rel);
    var meta: std.ArrayList(zx.Bucket.Header) = .empty;
    try meta.append(arena, staged);
    if (info) |i| try appendInfo(arena, &meta, i);
    try zx.bucket.put(arena, key, bytes, .{ .content_type = mimeOf(rel), .cache_control = immutable, .metadata = meta.items });
    return key;
}

/// Size and placeholder of the image at `key` (`images/…`), when known.
pub fn imageInfo(arena: std.mem.Allocator, key: []const u8) !?Info {
    const obj = try zx.bucket.head(arena, key) orelse return null;
    return infoOf(obj.meta);
}

/// Records the size and placeholder of an image already stored.
pub fn setImageInfo(arena: std.mem.Allocator, key: []const u8, info: Info) !void {
    const obj = try zx.bucket.get(arena, key, .{}) orelse return error.NotFound;
    var meta: std.ArrayList(zx.Bucket.Header) = .empty;
    for (obj.meta.metadata) |h| if (!isInfo(h.name)) try meta.append(arena, h);
    try appendInfo(arena, &meta, info);
    try zx.bucket.put(arena, key, obj.body, .{ .content_type = obj.meta.content_type orelse mimeOf(key), .cache_control = immutable, .metadata = meta.items });
}

pub const Staged = struct { file: git.Repository.File, metadata: []const zx.Bucket.Header };

/// Staged images `markdown` refers to (and their AVIF versions), to commit along with the post.
pub fn stagedImages(arena: std.mem.Allocator, markdown: []const u8) ![]const Staged {
    var files: std.ArrayList(Staged) = .empty;
    for (try imageKeys(arena, markdown)) |key| {
        const alt = siblingKey(arena, key, ".avif");
        for ([_]?[]const u8{ key, if (alt != null and !std.mem.eql(u8, alt.?, key)) alt else null }) |k| {
            const obj = try zx.bucket.get(arena, k orelse continue, .{}) orelse continue;
            if (obj.meta.get(staged.name) == null) continue;
            try files.append(arena, .{ .file = .{ .path = k.?, .content = obj.body }, .metadata = obj.meta.metadata });
        }
    }
    return files.items;
}

/// The distinct `images/…` keys `text` refers to.
pub fn imageKeys(arena: std.mem.Allocator, text: []const u8) ![]const []const u8 {
    var keys: std.ArrayList([]const u8) = .empty;
    var it = std.mem.splitSequence(u8, text, "images/");
    _ = it.next();
    while (it.next()) |rest| {
        const end = std.mem.indexOfAny(u8, rest, " \t\r\n)\"'") orelse rest.len;
        if (end == 0) continue;
        const key = try arena.print("images/{s}", .{rest[0..end]});
        for (keys.items) |k| {
            if (std.mem.eql(u8, k, key)) break;
        } else try keys.append(arena, key);
    }
    return keys.items;
}

/// Clears the staged mark once the images are committed.
pub fn unstage(arena: std.mem.Allocator, files: []const Staged) void {
    for (files) |f| {
        var meta: std.ArrayList(zx.Bucket.Header) = .empty;
        for (f.metadata) |h| if (!std.mem.eql(u8, h.name, staged.name)) meta.append(arena, h) catch {};
        zx.bucket.put(arena, f.file.path, f.file.content, .{ .content_type = mimeOf(f.file.path), .cache_control = immutable, .metadata = meta.items }) catch |err|
            std.log.warn("blog.store: unstaging {s} failed: {any}", .{ f.file.path, err });
    }
}

const staged: zx.Bucket.Header = .{ .name = "staged", .value = "1" };

const pending_prefix = "pending/";

/// Keeps a published post file (`path` in the repository) until the next sync.
pub fn putPending(path: []const u8, content: []const u8) !void {
    var buf: [512]u8 = undefined;
    const key = std.fmt.bufPrint(&buf, pending_prefix ++ "{s}", .{path}) catch return error.InvalidPath;
    try zx.bucket.put(zx.allocator, key, content, .{ .content_type = "text/markdown; charset=utf-8" });
}

/// Published post files the repository doesn't have yet.
pub fn pending(arena: std.mem.Allocator) ![]const git.Repository.File {
    const list = try zx.bucket.list(arena, .{ .prefix = pending_prefix });
    const files = try arena.alloc(git.Repository.File, list.objects.len);
    var n: usize = 0;
    for (list.objects) |meta| {
        const obj = try zx.bucket.get(arena, meta.key, .{}) orelse continue;
        files[n] = .{ .path = meta.key[pending_prefix.len..], .content = obj.body };
        n += 1;
    }
    return files[0..n];
}

/// What a sync commits: pending posts and the staged images they use.
pub const Changes = struct {
    posts: []const git.Repository.File,
    images: []const Staged,

    pub fn files(c: Changes, arena: std.mem.Allocator) ![]const git.Repository.File {
        const out = try arena.alloc(git.Repository.File, c.posts.len + c.images.len);
        @memcpy(out[0..c.posts.len], c.posts);
        for (out[c.posts.len..], c.images) |*f, img| f.* = img.file;
        return out;
    }
};

pub fn changes(arena: std.mem.Allocator) !Changes {
    const posts = try pending(arena);
    var images: std.ArrayList(Staged) = .empty;
    for (posts) |p| for (try stagedImages(arena, p.content)) |img| {
        for (images.items) |have| {
            if (std.mem.eql(u8, have.file.path, img.file.path)) break;
        } else try images.append(arena, img);
    };
    return .{ .posts = posts, .images = images.items };
}

/// After a sync: the repository has these now.
pub fn synced(arena: std.mem.Allocator, c: Changes) void {
    unstage(arena, c.images);
    for (c.posts) |p| {
        const key = arena.print(pending_prefix ++ "{s}", .{p.path}) catch continue;
        zx.bucket.delete(arena, key) catch |err| std.log.warn("blog.store: clearing {s} failed: {any}", .{ key, err });
    }
}

fn appendInfo(arena: std.mem.Allocator, meta: *std.ArrayList(zx.Bucket.Header), info: Info) !void {
    try meta.append(arena, .{ .name = "width", .value = try arena.print("{d}", .{info.width}) });
    try meta.append(arena, .{ .name = "height", .value = try arena.print("{d}", .{info.height}) });
    if (info.placeholder.len > 0) try meta.append(arena, .{ .name = "placeholder", .value = info.placeholder });
}

fn isInfo(name: []const u8) bool {
    return std.mem.eql(u8, name, "width") or std.mem.eql(u8, name, "height") or std.mem.eql(u8, name, "placeholder");
}

fn infoOf(meta: zx.Bucket.Meta) ?Info {
    return .parse(meta.get("width") orelse return null, meta.get("height") orelse return null, meta.get("placeholder") orelse "");
}

/// `html` with sizes and placeholders on the images known to the bucket.
pub fn annotate(arena: std.mem.Allocator, html_src: []const u8) ![]const u8 {
    var infos: placeholder.Infos = .empty;
    for (try placeholder.imageSrcs(arena, html_src)) |src| {
        if (!std.mem.startsWith(u8, src, "/blog/images/") or infos.contains(src)) continue;
        const info = imageInfo(arena, src["/blog/".len..]) catch |err| {
            std.log.warn("blog.store: reading {s} failed: {any}", .{ src, err });
            continue;
        } orelse continue;
        try infos.put(arena, src, info);
    }
    return placeholder.annotate(arena, html_src, &infos);
}

/// A post's HTML when it was rendered from exactly `markdown`.
pub fn html(arena: std.mem.Allocator, slug: []const u8, markdown: []const u8) !?[]const u8 {
    const obj = try zx.bucket.get(arena, try htmlKey(arena, slug), .{}) orelse return null;
    const want = try hash(arena, markdown);
    return if (std.mem.eql(u8, obj.meta.get("source") orelse "", want)) obj.body else null;
}

pub fn putHtml(arena: std.mem.Allocator, slug: []const u8, markdown: []const u8, rendered: []const u8) !void {
    try zx.bucket.put(arena, try htmlKey(arena, slug), rendered, .{
        .content_type = "text/html; charset=utf-8",
        .metadata = &.{.{ .name = "source", .value = try hash(arena, markdown) }},
    });
}

/// Image `src`s in posts: `images/…` in the repository, `/blog/images/…` on the site.
pub fn publicSrc(src: []const u8, buf: []u8) []const u8 {
    if (!std.mem.startsWith(u8, src, "images/")) return src;
    return std.fmt.bufPrint(buf, "/blog/{s}", .{src}) catch src;
}

const immutable = "public, max-age=31536000, immutable";

fn imageKey(arena: std.mem.Allocator, rel: []const u8) ![]const u8 {
    if (rel.len == 0 or std.mem.indexOf(u8, rel, "..") != null or rel[0] == '/') return error.InvalidPath;
    return arena.print("images/{s}", .{rel});
}

/// `key` with its extension replaced by `ext`; null for GIF and SVG, which aren't re-encoded.
fn siblingKey(arena: std.mem.Allocator, key: []const u8, ext: []const u8) ?[]const u8 {
    const mime = mimeOf(key);
    if (std.mem.eql(u8, mime, "image/gif") or std.mem.eql(u8, mime, "image/svg+xml")) return null;
    const dot = std.mem.lastIndexOfScalar(u8, key, '.') orelse return null;
    return arena.print("{s}{s}", .{ key[0..dot], ext }) catch null;
}

fn htmlKey(arena: std.mem.Allocator, slug: []const u8) ![]const u8 {
    return arena.print("posts/{s}.html", .{slug});
}

fn hash(arena: std.mem.Allocator, markdown: []const u8) ![]const u8 {
    return arena.print("{x}", .{std.hash.Wyhash.hash(0, markdown)});
}

/// Lowercase letters, digits, `-` and `.`; anything else becomes `-`.
fn fileName(arena: std.mem.Allocator, name: []const u8) ![]const u8 {
    const base = std.fs.path.basename(name);
    if (base.len == 0) return error.InvalidPath;
    const out = try arena.alloc(u8, base.len);
    for (base, out) |c, *o| o.* = if (std.ascii.isAlphanumeric(c) or c == '.') std.ascii.toLower(c) else '-';
    return out;
}

pub fn mimeOf(path: []const u8) []const u8 {
    const types = [_]struct { []const u8, []const u8 }{
        .{ ".png", "image/png" },   .{ ".jpg", "image/jpeg" }, .{ ".jpeg", "image/jpeg" }, .{ ".webp", "image/webp" },
        .{ ".gif", "image/gif" },   .{ ".svg", "image/svg+xml" }, .{ ".avif", "image/avif" },
    };
    for (types) |t| if (std.ascii.endsWithIgnoreCase(path, t[0])) return t[1];
    return "application/octet-stream";
}
