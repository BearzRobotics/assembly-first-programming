//! compare: why "return at the first difference" leaks. Two comparison functions that count how many bytes they look at;
//! the count stands in for the time. (A real timing attack measures microseconds with noise; the mechanism is the same.)
const std = @import("std");

pub fn earlyExit(a: []const u8, b: []const u8, looked: *usize) bool {
    if (a.len != b.len) return false;
    for (a, b) |x, y| {
        looked.* += 1;
        if (x != y) return false;
    }
    return true;
}

pub fn constantTime(a: []const u8, b: []const u8, looked: *usize) bool {
    if (a.len != b.len) return false;
    var diff: u8 = 0;
    for (a, b) |x, y| {
        looked.* += 1;
        diff |= x ^ y;
    }
    return diff == 0;
}

const secret = "hunter2!";

/// recover the secret using only the "bytes looked at" count from the early-exit comparison
fn recover(buf: []u8, guesses: *usize) void {
    @memset(buf, '!');
    for (0..buf.len) |pos| {
        var best: u8 = '!';
        var best_looked: usize = 0;
        for (33..127) |c| {
            buf[pos] = @intCast(c);
            var looked: usize = 0;
            guesses.* += 1;
            _ = earlyExit(secret, buf, &looked);
            if (looked > best_looked) {
                best_looked = looked;
                best = @intCast(c);
            }
        }
        buf[pos] = best;
    }
}

pub fn main(init: std.process.Init) !void {
    const io = init.io;
    var obuf: [2048]u8 = undefined;
    var w = std.Io.File.stdout().writer(io, &obuf);
    const out = &w.interface;
    try out.writeAll("guess      early-exit looked at   constant-time looked at\n");
    for ([_][]const u8{ "xxxxxxxx", "hxxxxxxx", "huxxxxxx", "hunxxxxx", "hunterxx", "hunter2!" }) |g| {
        var e: usize = 0;
        var c: usize = 0;
        const eq = earlyExit(secret, g, &e);
        _ = constantTime(secret, g, &c);
        try out.print("{s}   {d}                      {d}{s}\n", .{ g, e, c, if (eq) "   (equal)" else "" });
    }
    var buf: [secret.len]u8 = undefined;
    var guesses: usize = 0;
    recover(&buf, &guesses);
    try out.print("recovered from the counts alone: {s} in {d} guesses (brute force over the same alphabet: up to 94^8 = 6095689385410816)\n", .{ buf, guesses });
    try out.flush();
}

test "both comparisons agree on equality" {
    var n: usize = 0;
    try std.testing.expect(earlyExit("abc", "abc", &n));
    try std.testing.expect(constantTime("abc", "abc", &n));
    try std.testing.expect(!earlyExit("abc", "abd", &n));
    try std.testing.expect(!constantTime("abc", "abd", &n));
    try std.testing.expect(std.crypto.timing_safe.eql([3]u8, "abc".*, "abc".*));
}
