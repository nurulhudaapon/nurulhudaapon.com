//! What the site serves from `zx.bucket` (R2). The git repository stays the source of truth;
//! anything missing here is read from the repository once and kept.
const std = @import("std");
const zx = @import("zx");
const git = @import("git.zig");

pub const Image = struct { bytes: []const u8, mime: []const u8 };

/// `rel` is the path below the repository's `images/` directory.
pub fn image(arena: std.mem.Allocator, io: std.Io, rel: []const u8) !Image {
    const key = try imageKey(arena, rel);
    if (try zx.bucket.get(arena, key, .{})) |obj| return .{ .bytes = obj.body, .mime = obj.meta.content_type orelse mimeOf(rel) };

    const bytes = git.blogs.readFile(arena, io, key) catch |err| switch (err) {
        error.FileNotFound, error.RepositoryNotFound => return error.NotFound,
        else => return err,
    };
    const mime = mimeOf(rel);
    zx.bucket.put(key, bytes, .{ .content_type = mime, .cache_control = immutable }) catch |err|
        zx.log.warn("blog.store: backfill {s} failed: {any}", .{ key, err });
    return .{ .bytes = bytes, .mime = mime };
}

/// Keeps an uploaded image until its post is published; the editor shows it
/// from here meanwhile. Returns its markdown `src`, relative so the file
/// renders in the repository too.
pub fn stageImage(arena: std.mem.Allocator, slug: []const u8, name: []const u8, bytes: []const u8) ![]const u8 {
    const rel = try arena.print("{s}/{s}", .{ slug, try fileName(arena, name) });
    const key = try imageKey(arena, rel);
    try zx.bucket.put(key, bytes, .{ .content_type = mimeOf(rel), .cache_control = immutable, .metadata = staged });
    return key;
}

/// Staged images `markdown` refers to, to commit along with the post.
pub fn stagedImages(arena: std.mem.Allocator, markdown: []const u8) ![]const git.Repository.File {
    var files: std.ArrayList(git.Repository.File) = .empty;
    var it = std.mem.splitSequence(u8, markdown, "images/");
    _ = it.next();
    while (it.next()) |rest| {
        const end = std.mem.indexOfAny(u8, rest, " \t\r\n)\"'") orelse rest.len;
        const key = try arena.print("images/{s}", .{rest[0..end]});
        for (files.items) |f| {
            if (std.mem.eql(u8, f.path, key)) break;
        } else {
            const obj = try zx.bucket.get(arena, key, .{}) orelse continue;
            if (obj.meta.get(staged[0].name) != null) try files.append(arena, .{ .path = key, .content = obj.body });
        }
    }
    return files.items;
}

/// Clears the staged mark once the images are committed.
pub fn unstage(files: []const git.Repository.File) void {
    for (files) |f| zx.bucket.put(f.path, f.content, .{ .content_type = mimeOf(f.path), .cache_control = immutable }) catch |err|
        zx.log.warn("blog.store: unstaging {s} failed: {any}", .{ f.path, err });
}

const staged: []const zx.Bucket.Header = &.{.{ .name = "staged", .value = "1" }};

/// A post's HTML when it was rendered from exactly `markdown`.
pub fn html(arena: std.mem.Allocator, slug: []const u8, markdown: []const u8) !?[]const u8 {
    const obj = try zx.bucket.get(arena, try htmlKey(arena, slug), .{}) orelse return null;
    const want = try hash(arena, markdown);
    return if (std.mem.eql(u8, obj.meta.get("source") orelse "", want)) obj.body else null;
}

pub fn putHtml(arena: std.mem.Allocator, slug: []const u8, markdown: []const u8, rendered: []const u8) !void {
    try zx.bucket.put(try htmlKey(arena, slug), rendered, .{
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
