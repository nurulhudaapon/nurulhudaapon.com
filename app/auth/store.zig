// Sessions and passkeys in `auth_sessions` and `auth_passkeys` (app/db/migrations/0011 and 0012).
const std = @import("std");
const zx = @import("zx");
const kit = @import("kit");
const Auth = zx.Auth;
const Allocator = std.mem.Allocator;

pub const passkeys: kit.auth.store.Passkeys = .{
    .put = putPasskey,
    .get = getPasskey,
    .list = listPasskeys,
    .use = usePasskey,
    .delete = deletePasskey,
};

// Whether to offer signing in with a passkey.
pub fn hasPasskeys(arena: Allocator) bool {
    const found = zx.db.row(arena, struct { ok: i64 }, "SELECT 1 AS ok FROM auth_passkeys LIMIT 1", .{}) catch return false;
    return found != null;
}

pub fn putSession(_: ?*anyopaque, token_hash: []const u8, owner: Auth.Account, max_age_s: i64) anyerror!void {
    var arena: std.heap.ArenaAllocator = .init(zx.allocator);
    defer arena.deinit();
    _ = try zx.db.batch(arena.allocator(), .{
        .expired = zx.Db.query.run("DELETE FROM auth_sessions WHERE expires_at <= unixepoch()", .{}),
        .session = zx.Db.query.run(
            \\INSERT INTO auth_sessions (token_hash, provider, account_id, login, created_at, expires_at)
            \\VALUES (?1, ?2, ?3, ?4, unixepoch(), unixepoch() + ?5)
        , .{ token_hash, owner.provider, owner.id, owner.name, max_age_s }),
    }, .{});
}

pub fn getSession(_: ?*anyopaque, arena: Allocator, token_hash: []const u8) anyerror!?Auth.Account {
    return zx.db.row(arena, Auth.Account,
        \\SELECT provider, account_id AS id, login AS name, '' AS email FROM auth_sessions
        \\WHERE token_hash = ?1 AND expires_at > unixepoch()
    , .{token_hash});
}

pub fn deleteSession(_: ?*anyopaque, token_hash: []const u8) anyerror!void {
    _ = try zx.db.run("DELETE FROM auth_sessions WHERE token_hash = ?1", .{token_hash});
}

const PasskeyRow = struct {
    id: []const u8,
    provider: []const u8,
    account_id: []const u8,
    login: []const u8,
    name: []const u8,
    algorithm: i64,
    public_key: []const u8,
    sign_count: i64,
    created_at: i64,
    last_used_at: ?i64,

    const select =
        \\SELECT credential_id AS id, provider, account_id, login, name, algorithm, public_key, sign_count, created_at, last_used_at
        \\FROM auth_passkeys
    ;

    fn passkey(row: PasskeyRow, arena: Allocator) !Auth.Passkey {
        return .{
            .id = row.id,
            .owner = .{ .provider = row.provider, .id = row.account_id, .name = row.login },
            .name = row.name,
            .algorithm = std.enums.fromInt(Auth.WebAuthn.Algorithm, row.algorithm) orelse return error.UnsupportedAlgorithm,
            .public_key = try Auth.WebAuthn.decode(arena, row.public_key),
            .sign_count = std.math.cast(u32, row.sign_count) orelse return error.InvalidSignCount,
            .created_at = row.created_at,
            .last_used_at = row.last_used_at,
        };
    }
};

fn putPasskey(_: ?*anyopaque, passkey: Auth.Passkey) anyerror!void {
    var buffer: [128]u8 = undefined;
    var fba: std.heap.FixedBufferAllocator = .init(&buffer);
    _ = try zx.db.run(
        \\INSERT INTO auth_passkeys (credential_id, provider, account_id, login, name, algorithm, public_key, sign_count, created_at)
        \\VALUES (?1, ?2, ?3, ?4, ?5, ?6, ?7, ?8, ?9)
    , .{
        passkey.id,
        passkey.owner.provider,
        passkey.owner.id,
        passkey.owner.name,
        passkey.name,
        @backingInt(passkey.algorithm),
        try Auth.WebAuthn.encode(fba.allocator(), passkey.public_key),
        @as(i64, passkey.sign_count),
        passkey.created_at,
    });
}

fn getPasskey(_: ?*anyopaque, arena: Allocator, id: []const u8) anyerror!?Auth.Passkey {
    const row = try zx.db.row(arena, PasskeyRow, PasskeyRow.select ++ " WHERE credential_id = ?1", .{id}) orelse return null;
    return try row.passkey(arena);
}

fn listPasskeys(_: ?*anyopaque, arena: Allocator, owner: Auth.Account) anyerror![]const Auth.Passkey {
    const rows = try zx.db.rows(arena, PasskeyRow, PasskeyRow.select ++ " WHERE provider = ?1 AND account_id = ?2 ORDER BY created_at", .{ owner.provider, owner.id });
    const out = try arena.alloc(Auth.Passkey, rows.len);
    for (out, rows) |*passkey, row| passkey.* = try row.passkey(arena);
    return out;
}

fn usePasskey(_: ?*anyopaque, id: []const u8, sign_count: u32) anyerror!void {
    _ = try zx.db.run("UPDATE auth_passkeys SET sign_count = ?2, last_used_at = unixepoch() WHERE credential_id = ?1", .{ id, @as(i64, sign_count) });
}

fn deletePasskey(_: ?*anyopaque, id: []const u8, owner: Auth.Account) anyerror!void {
    _ = try zx.db.run("DELETE FROM auth_passkeys WHERE credential_id = ?1 AND provider = ?2 AND account_id = ?3", .{ id, owner.provider, owner.id });
}
