const kit = @import("kit");

const migrations = [_]kit.db.Migration{
    .{ .name = "0001_init.sql", .sql = @embedFile("migrations/0001_init.sql") },
    .{ .name = "0002_init_data.sql", .sql = @embedFile("migrations/0002_init_data.sql") },
    .{ .name = "0003_bookings.sql", .sql = @embedFile("migrations/0003_bookings.sql") },
    .{ .name = "0004_admin.sql", .sql = @embedFile("migrations/0004_admin.sql") },
    .{ .name = "0005_spam.sql", .sql = @embedFile("migrations/0005_spam.sql") },
    .{ .name = "0006_finance.sql", .sql = @embedFile("migrations/0006_finance.sql") },
    .{ .name = "0008_finance_stale.sql", .sql = @embedFile("migrations/0008_finance_stale.sql") },
    .{ .name = "0009_mcp.sql", .sql = @embedFile("migrations/0009_mcp.sql") },
    .{ .name = "0010_finance_accounts.sql", .sql = @embedFile("migrations/0010_finance_accounts.sql") },
    .{ .name = "0011_auth_sessions.sql", .sql = @embedFile("migrations/0011_auth_sessions.sql") },
    .{ .name = "0012_auth_passkeys.sql", .sql = @embedFile("migrations/0012_auth_passkeys.sql") },
    .{ .name = "0013_finance_positions.sql", .sql = @embedFile("migrations/0013_finance_positions.sql") },
    .{ .name = "0014_calendars.sql", .sql = @embedFile("migrations/0014_calendars.sql") },
    .{ .name = "0015_calendar_feeds.sql", .sql = @embedFile("migrations/0015_calendar_feeds.sql") },
    .{ .name = "0016_mcp_hashed_tokens.sql", .sql = @embedFile("migrations/0016_mcp_hashed_tokens.sql") },
    .{ .name = "0017_travel.sql", .sql = @embedFile("migrations/0017_travel.sql") },
    .{ .name = "0018_travel_edits.sql", .sql = @embedFile("migrations/0018_travel_edits.sql") },
    .{ .name = "0019_travel_photos.sql", .sql = @embedFile("migrations/0019_travel_photos.sql") },
};

pub fn run() !void {
    try kit.db.migrate(&migrations, .{});
}
