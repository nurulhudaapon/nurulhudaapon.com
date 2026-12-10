// Post editing shared by /admin/posts and MCP: drafts in KV, publishing to the bucket, syncing to git.
const std = @import("std");
const zx = @import("zx");
const posts = @import("posts.zig");
const store = @import("store.zig");
const git = @import("git.zig");

/// The fields the editor owns; null keeps the current draft's (or published) value.
pub const Fields = struct {
    title: ?[]const u8 = null,
    subtitle: ?[]const u8 = null,
    cover: ?[]const u8 = null,
    body: ?[]const u8 = null,
};

pub const Content = struct { title: []const u8, subtitle: []const u8, cover: []const u8, body: []const u8 };

pub fn drafts() zx.Kv {
    return zx.kv.scoped(.admin_drafts);
}

pub fn source(arena: std.mem.Allocator, io: std.Io, slug: []const u8) !?posts.Source {
    return posts.source(arena, io, slug) catch |err| switch (err) {
        error.PostNotFound => null,
        else => err,
    };
}

pub fn draft(arena: std.mem.Allocator, slug: []const u8) !?[]const u8 {
    return drafts().get(arena, slug);
}

/// Slugs of drafts that were never published.
pub fn newDrafts(arena: std.mem.Allocator, sources: []const posts.Source) ![]const []const u8 {
    var out: std.ArrayList([]const u8) = .empty;
    for (try drafts().list(arena, "")) |slug| {
        for (sources) |s| {
            if (std.mem.eql(u8, s.slug, slug)) break;
        } else try out.append(arena, slug);
    }
    return out.items;
}

pub fn contentOf(markdown: []const u8) Content {
    const file: posts.File = .parse(markdown);
    return .{ .title = file.title, .subtitle = file.subtitle, .cover = file.cover, .body = file.body };
}

const Edit = struct { slug: []const u8, file: posts.File, source: ?posts.Source };

// `slug` empty starts a new post, named after its title.
fn edit(arena: std.mem.Allocator, io: std.Io, slug: []const u8, fields: Fields) !Edit {
    const src = if (slug.len > 0) try source(arena, io, slug) else null;
    const saved = if (slug.len > 0) try draft(arena, slug) else null;
    if (slug.len > 0 and src == null and saved == null) return error.PostNotFound;
    const base: posts.File = if (src) |s| .parse(s.markdown) else .{};
    const current: posts.File = if (saved) |d| .parse(d) else base;

    var file = base;
    inline for (@typeInfo(Fields).@"struct".field_names) |name| {
        const raw = std.mem.trim(u8, @field(fields, name) orelse @field(current, name), " \t\r\n");
        @field(file, name) = try std.mem.replaceOwned(u8, arena, raw, "\r\n", "\n");
    }
    if (file.title.len == 0) return error.MissingTitle;

    const named = if (slug.len > 0) slug else try posts.slugify(arena, file.title);
    if (named.len == 0) return error.MissingTitle;
    if (slug.len == 0 and (try source(arena, io, named) != null or try draft(arena, named) != null)) return error.SlugTaken;
    return .{ .slug = named, .file = file, .source = src };
}

/// Saves a draft; the live post is untouched until `publish`. Returns the slug.
pub fn saveDraft(arena: std.mem.Allocator, io: std.Io, slug: []const u8, fields: Fields) ![]const u8 {
    const e = try edit(arena, io, slug, fields);
    try drafts().put(e.slug, try e.file.compose(arena, e.slug), .{});
    return e.slug;
}

/// Makes the post live until the next `sync` commits it. `rendered` is the
/// body's HTML when the caller already has it; without it the page renders on view.
pub fn publish(arena: std.mem.Allocator, io: std.Io, slug: []const u8, fields: Fields, rendered: []const u8) ![]const u8 {
    var e = try edit(arena, io, slug, fields);
    e.file.draft = false;
    if (e.file.published_at.len == 0) e.file.published_at = try posts.isoTimestamp(arena, io);
    const path = if (e.source) |s| s.path else try std.fmt.allocPrint(arena, "{s}.md", .{e.slug});
    try store.putPending(path, try e.file.compose(arena, e.slug));

    if (rendered.len > 0) if (store.annotate(arena, rendered)) |annotated| {
        store.putHtml(arena, e.slug, std.mem.trim(u8, e.file.body, " \t\r\n"), annotated) catch |err|
            std.log.warn("posts: storing html for {s} failed: {any}", .{ e.slug, err });
    } else |err| std.log.warn("posts: annotating html for {s} failed: {any}", .{ e.slug, err });
    drafts().delete(e.slug) catch {};
    const pages = zx.kv.scoped(.@"page-cache");
    for ([_][]const u8{ "/blog", try std.fmt.allocPrint(arena, "/blog/{s}", .{e.slug}) }) |p| pages.delete(p) catch {};
    return e.slug;
}

/// Drops the draft. Returns the published version, or null when the post never was.
pub fn discard(arena: std.mem.Allocator, io: std.Io, slug: []const u8) !?Content {
    if (slug.len > 0) try drafts().delete(slug);
    const s = (if (slug.len > 0) try source(arena, io, slug) else null) orelse return null;
    return contentOf(s.markdown);
}

pub const Synced = struct { posts: usize, images: usize };

/// Commits published posts and the images they use to git.
pub fn sync(arena: std.mem.Allocator, io: std.Io, raw_message: []const u8) !Synced {
    const message = std.mem.trim(u8, raw_message, " \t\r\n");
    if (message.len == 0) return error.MissingMessage;
    if ((try git.missingSecrets(arena)).len > 0) return error.MissingSecrets;

    const changes = try store.changes(arena);
    if (changes.posts.len == 0) return .{ .posts = 0, .images = 0 };
    try git.blogs.commit(arena, io, try changes.files(arena), message);
    store.synced(arena, changes);
    return .{ .posts = changes.posts.len, .images = changes.images.len };
}

pub const max_image_bytes = 10 * 1024 * 1024;

/// Stores an image for a post; returns its `src` for the markdown.
pub fn stageImage(arena: std.mem.Allocator, slug: []const u8, name: []const u8, bytes: []const u8, info: ?store.Info) ![]const u8 {
    if (bytes.len == 0 or bytes.len > max_image_bytes) return error.InvalidImage;
    if (!std.mem.eql(u8, slug, try posts.slugify(arena, slug))) return error.InvalidImage;
    return store.stageImage(arena, slug, name, bytes, info);
}
