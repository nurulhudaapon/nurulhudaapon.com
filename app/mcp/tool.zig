// Typed MCP tools: a handler's args struct is its input schema, derived at comptime.
const std = @import("std");
const zx = @import("zx");
const mcp = zx.mcp;

pub const Context = struct {
    arena: std.mem.Allocator,
    io: std.Io,
    route: zx.RouteContext,

    pub fn now(c: *const Context) i64 {
        return std.Io.Timestamp.now(c.io, .real).toSeconds();
    }
};

pub const Server = mcp.Server(*Context);
pub const Result = anyerror!mcp.ToolResult;

pub const Effect = enum { read, write, destructive };

pub const Def = struct {
    tool: mcp.types.Tool,
    handler: Server.Handler,
};

/// `handler` is `fn (*Context) Result` or `fn (*Context, Args) Result`. Fields
/// without a default are required; `Args.docs` may describe fields by name.
pub fn def(comptime name: []const u8, comptime effect: Effect, comptime description: []const u8, comptime handler: anytype) Def {
    const params = @typeInfo(@TypeOf(handler)).@"fn".param_types;
    const Args = if (params.len == 2) params[1].? else struct {};
    const wrapped = struct {
        fn call(c: *Context, raw: ?std.json.Value) Result {
            if (params.len == 1) return handler(c);
            const args = parse(Args, c.arena, raw) catch |err|
                return mcp.ToolResult.err(c.arena, try c.arena.print("Invalid arguments ({s}). Expected: {s}", .{ @errorName(err), comptime schema(Args) }));
            return handler(c, args);
        }
    };
    return .{
        .tool = .{
            .name = name,
            .description = description,
            .input_schema_json = comptime schema(Args),
            .annotations = annotations(effect),
        },
        .handler = wrapped.call,
    };
}

pub fn ok(c: *Context, value: anytype) Result {
    return mcp.ToolResult.fromValue(c.arena, value);
}

pub fn fail(c: *Context, message: []const u8) Result {
    return mcp.ToolResult.err(c.arena, message);
}

fn annotations(effect: Effect) mcp.types.ToolAnnotations {
    return switch (effect) {
        .read => .{ .read_only_hint = true, .idempotent_hint = true },
        .write => .{ .read_only_hint = false, .destructive_hint = false },
        .destructive => .{ .read_only_hint = false, .destructive_hint = true },
    };
}

const parse_options: std.json.ParseOptions = .{ .allocate = .alloc_always };

pub fn parse(comptime Args: type, arena: std.mem.Allocator, raw: ?std.json.Value) !Args {
    const value = raw orelse return std.json.parseFromSliceLeaky(Args, arena, "{}", parse_options);
    return std.json.parseFromValueLeaky(Args, arena, value, parse_options);
}

pub fn schema(comptime Args: type) []const u8 {
    return comptime object(Args);
}

fn object(comptime T: type) []const u8 {
    @setEvalBranchQuota(100_000);
    var props: []const u8 = "";
    var required: []const u8 = "";
    const info = @typeInfo(T).@"struct";
    for (info.field_names, info.field_types, info.field_attrs) |name, F, attrs| {
        const doc: ?[]const u8 = if (@hasDecl(T, "docs") and @hasField(@TypeOf(T.docs), name)) @field(T.docs, name) else null;
        props = props ++ (if (props.len > 0) "," else "") ++ quote(name) ++ ":" ++ property(F, doc);
        if (attrs.default_value_ptr == null) required = required ++ (if (required.len > 0) "," else "") ++ quote(name);
    }
    return "{\"type\":\"object\",\"properties\":{" ++ props ++ "}" ++
        (if (required.len > 0) ",\"required\":[" ++ required ++ "]" else "") ++
        ",\"additionalProperties\":false}";
}

fn property(comptime T: type, comptime doc: ?[]const u8) []const u8 {
    const body = members(T);
    return "{" ++ body ++ (if (doc) |d| ",\"description\":" ++ quote(d) else "") ++ "}";
}

fn members(comptime T: type) []const u8 {
    if (T == []const u8) return "\"type\":\"string\"";
    return switch (@typeInfo(T)) {
        .bool => "\"type\":\"boolean\"",
        .int => "\"type\":\"integer\"",
        .float => "\"type\":\"number\"",
        .optional => |o| members(o.child),
        .@"enum" => |e| blk: {
            var names: []const u8 = "";
            for (e.field_names) |n| names = names ++ (if (names.len > 0) "," else "") ++ quote(n);
            break :blk "\"type\":\"string\",\"enum\":[" ++ names ++ "]";
        },
        .pointer => |p| if (p.size == .slice) "\"type\":\"array\",\"items\":{" ++ members(p.child) ++ "}" else unsupported(T),
        .@"struct" => blk: {
            const o = object(T);
            break :blk o[1 .. o.len - 1];
        },
        else => unsupported(T),
    };
}

fn unsupported(comptime T: type) noreturn {
    @compileError("mcp tool: no JSON schema for " ++ @typeName(T));
}

fn quote(comptime s: []const u8) []const u8 {
    var out: []const u8 = "\"";
    for (s) |ch| out = out ++ switch (ch) {
        '"' => "\\\"",
        '\\' => "\\\\",
        '\n' => "\\n",
        else => &[_]u8{ch},
    };
    return out ++ "\"";
}

test "schema marks fields without defaults as required" {
    const Args = struct {
        slug: []const u8,
        limit: ?i64 = null,
        filter: enum { a, b } = .a,
        tags: []const []const u8 = &.{},

        pub const docs = .{ .slug = "Post \"slug\"" };
    };
    try std.testing.expectEqualStrings(
        \\{"type":"object","properties":{"slug":{"type":"string","description":"Post \"slug\""},"limit":{"type":"integer"},"filter":{"type":"string","enum":["a","b"]},"tags":{"type":"array","items":{"type":"string"}}},"required":["slug"],"additionalProperties":false}
    , schema(Args));
}

test "parse fills defaults and rejects unknown fields" {
    const Args = struct { id: i64, note: []const u8 = "" };
    var arena: std.heap.ArenaAllocator = .init(std.testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();

    const v = try std.json.parseFromSliceLeaky(std.json.Value, a, "{\"id\":3}", .{});
    const got = try parse(Args, a, v);
    try std.testing.expectEqual(@as(i64, 3), got.id);
    try std.testing.expectEqualStrings("", got.note);

    const bad = try std.json.parseFromSliceLeaky(std.json.Value, a, "{\"id\":3,\"nope\":1}", .{});
    try std.testing.expectError(error.UnknownField, parse(Args, a, bad));
    try std.testing.expectError(error.MissingField, parse(Args, a, null));
}
