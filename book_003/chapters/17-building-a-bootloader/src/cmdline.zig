//! The kernel command line: "key=value key2=value2 flag", words separated by spaces. The loader does not parse it; it only
//! passes the address (see bootinfo.zig). Every program that wants an option calls `get`.
const std = @import("std");

/// The value of `key`, "" for a bare flag, null when the key is absent.
pub fn get(line: []const u8, key: []const u8) ?[]const u8 {
    var it = std.mem.tokenizeScalar(u8, line, ' ');
    while (it.next()) |word| {
        if (std.mem.eql(u8, word, key)) return "";
        if (word.len > key.len and word[key.len] == '=' and std.mem.eql(u8, word[0..key.len], key))
            return word[key.len + 1 ..];
    }
    return null;
}

test "get finds values, flags and missing keys" {
    try std.testing.expectEqualStrings("div0", get("quiet scenario=div0 x=1", "scenario").?);
    try std.testing.expectEqualStrings("", get("quiet scenario=div0", "quiet").?);
    try std.testing.expect(get("scenario=div0", "scen") == null);
    try std.testing.expect(get("", "x") == null);
    try std.testing.expectEqualStrings("1", get("x=1 x=2", "x").?);
}
