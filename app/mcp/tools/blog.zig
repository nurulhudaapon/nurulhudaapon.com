const std = @import("std");
const tool = @import("../tool.zig");
const store = @import("../../blog/store.zig");
const git = @import("../../blog/git.zig");
const publishing = @import("../../blog/publishing.zig");
const posts = @import("../../blog/posts.zig");

const Context = tool.Context;
const Result = tool.Result;

pub const tools = [_]tool.Def{
    tool.def("list_blog_posts", .read, "Published blog posts as the site shows them (no body).", listPublished),
    tool.def("get_blog_post", .read, "One published post by slug, with its markdown body.", getPublished),
    tool.def("list_posts", .read, "Every post in the blog repository, including unpublished ones, " ++
        "with whether each has an unsaved draft or awaits a git sync; plus drafts of never-published posts.", listPosts),
    tool.def("get_post", .read, "A post's editable content: the draft when there is one, else the published file.", getPost),
    tool.def("save_post_draft", .write, "Save a draft without touching the live post. Omit slug to start a new post " ++
        "(its slug comes from the title). Omitted fields keep their current value.", saveDraft),
    tool.def("publish_post", .write, "Publish a post (applying any given fields first); it goes live now and is " ++
        "committed to git by sync_posts. Omit slug to publish a new post.", publish),
    tool.def("discard_post_draft", .destructive, "Throw away a post's draft. A never-published post is deleted.", discard),
    tool.def("sync_posts", .write, "Commit published posts and their images to the blog's git repository.", sync),
    tool.def("upload_post_image", .write, "Store an image for a post. Returns the src to use in markdown or as the cover.", uploadImage),
};

const PostSummary = struct {
    slug: []const u8,
    title: []const u8,
    brief: []const u8,
    url: []const u8,
    publishedAt: []const u8,
    readTimeInMinutes: u32,
};

fn listPublished(c: *Context) Result {
    const all = try posts.list(c.arena, c.io);
    const out = try c.arena.alloc(PostSummary, all.len);
    for (all, out) |p, *s| s.* = .{
        .slug = p.slug,
        .title = p.title,
        .brief = p.brief,
        .url = p.url,
        .publishedAt = p.date,
        .readTimeInMinutes = p.read_minutes,
    };
    return tool.ok(c, .{ .posts = out });
}

const Slug = struct {
    slug: []const u8,

    pub const docs = .{ .slug = "Post slug" };
};

fn getPublished(c: *Context, args: Slug) Result {
    const post = posts.get(c.arena, c.io, args.slug, .markdown) catch |err| switch (err) {
        error.PostNotFound => return tool.fail(c, "Post not found"),
        else => return err,
    };
    return tool.ok(c, .{
        .slug = post.slug,
        .title = post.title,
        .brief = post.brief,
        .url = post.url,
        .publishedAt = post.date,
        .readTimeInMinutes = post.read_minutes,
        .content = post.content,
        .coverImage = post.cover,
    });
}

const SourceOut = struct {
    slug: []const u8,
    title: []const u8,
    path: []const u8,
    published: bool,
    date: []const u8,
    read_minutes: u32,
    has_draft: bool,
    unsynced: bool,
};

fn listPosts(c: *Context) Result {
    const sources = try posts.sources(c.arena, c.io);
    const drafted = try publishing.drafts().list(c.arena, "");
    const pending = try store.pending(c.arena);
    const out = try c.arena.alloc(SourceOut, sources.len);
    for (sources, out) |s, *o| o.* = .{
        .slug = s.slug,
        .title = s.title,
        .path = s.path,
        .published = !s.draft,
        .date = s.date,
        .read_minutes = s.read_minutes,
        .has_draft = contains(drafted, s.slug),
        .unsynced = for (pending) |p| {
            if (std.mem.eql(u8, p.path, s.path)) break true;
        } else false,
    };
    return tool.ok(c, .{
        .posts = out,
        .new_drafts = try publishing.newDrafts(c.arena, sources),
        .missing_sync_secrets = try git.missingSecrets(c.arena),
    });
}

fn getPost(c: *Context, args: Slug) Result {
    const source = try publishing.source(c.arena, c.io, args.slug);
    const saved = try publishing.draft(c.arena, args.slug);
    const markdown = saved orelse (source orelse return tool.fail(c, "Post not found")).markdown;
    const file: posts.File = .parse(markdown);
    return tool.ok(c, .{
        .slug = args.slug,
        .published = if (source) |s| !s.draft else false,
        .has_draft = saved != null,
        .title = file.title,
        .subtitle = file.subtitle,
        .cover = file.cover,
        .body = file.body,
        .published_at = file.published_at,
    });
}

const Edit = struct {
    slug: []const u8 = "",
    title: ?[]const u8 = null,
    subtitle: ?[]const u8 = null,
    cover: ?[]const u8 = null,
    body: ?[]const u8 = null,

    pub const docs = .{
        .slug = "Existing post slug; omit for a new post",
        .cover = "Image src, e.g. from upload_post_image; empty removes it",
        .body = "Markdown, without frontmatter",
    };

    fn fields(e: Edit) publishing.Fields {
        return .{ .title = e.title, .subtitle = e.subtitle, .cover = e.cover, .body = e.body };
    }
};

fn saveDraft(c: *Context, args: Edit) Result {
    const slug = publishing.saveDraft(c.arena, c.io, args.slug, args.fields()) catch |err| return editFailed(c, err);
    return tool.ok(c, .{ .slug = slug, .status = "draft" });
}

fn publish(c: *Context, args: Edit) Result {
    const slug = publishing.publish(c.arena, c.io, args.slug, args.fields(), "") catch |err| return editFailed(c, err);
    return tool.ok(c, .{
        .slug = slug,
        .status = "published",
        .url = try c.arena.print("/blog/{s}", .{slug}),
        .note = "Live now; run sync_posts to commit it to git.",
    });
}

fn editFailed(c: *Context, err: anyerror) Result {
    return switch (err) {
        error.MissingTitle => tool.fail(c, "Give the post a title first."),
        error.SlugTaken => tool.fail(c, "Another post already uses this title's slug."),
        error.PostNotFound => tool.fail(c, "Post not found"),
        else => err,
    };
}

fn discard(c: *Context, args: Slug) Result {
    const restored = try publishing.discard(c.arena, c.io, args.slug);
    return tool.ok(c, .{ .slug = args.slug, .deleted = restored == null });
}

fn sync(c: *Context, args: struct { message: []const u8 }) Result {
    const synced = publishing.sync(c.arena, c.io, args.message) catch |err| return switch (err) {
        error.MissingSecrets => tool.fail(c, "Set GIT_USERNAME and GIT_PASSWORD in .env to sync."),
        error.MissingMessage => tool.fail(c, "Write a commit message."),
        else => err,
    };
    return tool.ok(c, synced);
}

const Image = struct {
    slug: []const u8,
    name: []const u8,
    data: []const u8,
    width: ?u32 = null,
    height: ?u32 = null,

    pub const docs = .{
        .slug = "Post slug the image belongs to",
        .name = "File name with extension, e.g. diagram.webp",
        .data = "Image bytes, base64",
        .width = "Pixel width; with height, lets pages reserve space",
    };
};

fn uploadImage(c: *Context, args: Image) Result {
    const decoder = std.base64.standard.Decoder;
    const bytes = try c.arena.alloc(u8, decoder.calcSizeForSlice(args.data) catch return tool.fail(c, "data must be base64"));
    decoder.decode(bytes, args.data) catch return tool.fail(c, "data must be base64");

    const info: ?store.Info = if (args.width != null and args.height != null)
        store.Info.parse(try c.arena.print("{d}", .{args.width.?}), try c.arena.print("{d}", .{args.height.?}), "") orelse
            return tool.fail(c, "width and height must be positive and within limits")
    else
        null;
    const src = publishing.stageImage(c.arena, args.slug, args.name, bytes, info) catch |err| return switch (err) {
        error.InvalidImage => tool.fail(c, "Expected an image of at most 10 MB for an existing slug."),
        else => err,
    };
    return tool.ok(c, .{ .src = src });
}

fn contains(items: []const []const u8, item: []const u8) bool {
    for (items) |i| if (std.mem.eql(u8, i, item)) return true;
    return false;
}
