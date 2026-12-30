const std = @import("std");

const table = @embedFile("countries.tsv");

/// The English name of an ISO 3166 two-letter code, or the code itself.
pub fn countryName(code: []const u8) []const u8 {
    if (code.len != 2) return code;
    var it = std.mem.tokenizeScalar(u8, table, '\n');
    while (it.next()) |line| if (std.ascii.eqlIgnoreCase(line[0..2], code)) return line[3..];
    return code;
}

pub fn countryCode(text: []const u8) ?[]const u8 {
    const name = std.mem.trim(u8, text, " \t");
    var it = std.mem.tokenizeScalar(u8, table, '\n');
    while (it.next()) |line| {
        if (std.ascii.eqlIgnoreCase(line[0..2], name) or std.ascii.eqlIgnoreCase(line[3..], name)) return line[0..2];
    }
    return null;
}

pub fn flag(buf: *[8]u8, code: []const u8) []const u8 {
    if (code.len != 2) return "";
    var n: usize = 0;
    for (code) |ch| {
        if (!std.ascii.isAlphabetic(ch)) return "";
        n += std.unicode.utf8Encode(0x1F1E6 + @as(u21, std.ascii.toUpper(ch) - 'A'), buf[n..]) catch return "";
    }
    return buf[0..n];
}

test "countries" {
    try std.testing.expectEqualStrings("Bangladesh", countryName("BD"));
    try std.testing.expectEqualStrings("MY", countryCode("malaysia").?);
    try std.testing.expectEqual(@as(?[]const u8, null), countryCode("Atlantis"));
    var buf: [8]u8 = undefined;
    try std.testing.expectEqualStrings("🇧🇩", flag(&buf, "BD"));
}
