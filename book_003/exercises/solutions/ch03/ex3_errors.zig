// Exercise 3: parseHex with its own error set, and a buffer that errdefer frees on failure. Run it with `zig test ex3_errors.zig`.
const std = @import("std");

const HexError = error{ Empty, BadDigit, TooLong };

/// Parses up to 8 hex digits into a u32.
fn parseHex(s: []const u8) HexError!u32 {
    if (s.len == 0) return error.Empty;
    if (s.len > 8) return error.TooLong;
    var v: u32 = 0;
    for (s) |c| {
        const d: u32 = switch (c) {
            '0'...'9' => c - '0',
            'a'...'f' => c - 'a' + 10,
            'A'...'F' => c - 'A' + 10,
            else => return error.BadDigit,
        };
        v = v * 16 + d;
    }
    return v;
}

/// Parses every word of `text`; returns a slice the caller frees. On a bad word the buffer is freed here (errdefer).
fn parseAll(allocator: std.mem.Allocator, text: []const u8) ![]u32 {
    var words = std.mem.tokenizeScalar(u8, text, ' ');
    var out = try allocator.alloc(u32, std.mem.count(u8, text, " ") + 1);
    errdefer allocator.free(out);
    var n: usize = 0;
    while (words.next()) |w| : (n += 1) out[n] = try parseHex(w);
    return allocator.realloc(out, n);
}

test "parseHex" {
    try std.testing.expectEqual(@as(u32, 255), try parseHex("ff"));
    try std.testing.expectEqual(@as(u32, 0xDEADBEEF), try parseHex("DEADBEEF"));
    try std.testing.expectError(error.Empty, parseHex(""));
    try std.testing.expectError(error.BadDigit, parseHex("12g"));
    try std.testing.expectError(error.TooLong, parseHex("123456789"));
}

test "parseAll frees its buffer on success" {
    const v = try parseAll(std.testing.allocator, "1 a ff");
    defer std.testing.allocator.free(v);
    try std.testing.expectEqualSlices(u32, &.{ 1, 10, 255 }, v);
}

test "parseAll frees its buffer on failure (the testing allocator would report a leak)" {
    try std.testing.expectError(error.BadDigit, parseAll(std.testing.allocator, "1 zz 3"));
}
