//! LPQ framing: a frame is a 2-byte big-endian length N followed by N payload bytes.
//! The first payload byte is the command (request) or the status (response).
//! A TCP stream has no message boundaries: the Decoder collects bytes until a whole frame is there.
const std = @import("std");

pub const max_payload = 1024;
pub const Error = error{FrameTooLarge};

pub const Decoder = struct {
    buf: [2 + max_payload]u8 = undefined,
    len: usize = 0,

    /// Append bytes (at most what fits). Returns how many were taken.
    pub fn feed(d: *Decoder, bytes: []const u8) usize {
        const n = @min(bytes.len, d.buf.len - d.len);
        @memcpy(d.buf[d.len..][0..n], bytes[0..n]);
        d.len += n;
        return n;
    }

    /// The payload of the next complete frame, or null; the slice is valid until `consume`.
    pub fn next(d: *Decoder) Error!?[]const u8 {
        if (d.len < 2) return null;
        const n = std.mem.readInt(u16, d.buf[0..2], .big);
        if (n > max_payload) return error.FrameTooLarge;
        if (d.len < 2 + n) return null;
        return d.buf[2..][0..n];
    }

    /// Drop the frame returned by `next`.
    pub fn consume(d: *Decoder) void {
        const n = std.mem.readInt(u16, d.buf[0..2], .big);
        const total = 2 + @as(usize, n);
        std.mem.copyForwards(u8, d.buf[0 .. d.len - total], d.buf[total..d.len]);
        d.len -= total;
    }
};

/// Write a frame into out; returns its length.
pub fn encode(out: []u8, first: u8, data: []const u8) usize {
    const n: u16 = @intCast(1 + data.len);
    std.mem.writeInt(u16, out[0..2], n, .big);
    out[2] = first;
    @memcpy(out[3..][0..data.len], data);
    return 3 + data.len;
}

test "a frame split across feeds is found only when complete" {
    var d: Decoder = .{};
    var wire: [64]u8 = undefined;
    const n = encode(&wire, 'E', "hello");
    try std.testing.expectEqual(@as(usize, 8), n);
    for (wire[0 .. n - 1]) |b| {
        _ = d.feed(&.{b});
        try std.testing.expectEqual(@as(?[]const u8, null), try d.next());
    }
    _ = d.feed(wire[n - 1 .. n]);
    const f = (try d.next()).?;
    try std.testing.expectEqualStrings("Ehello", f);
    d.consume();
    try std.testing.expectEqual(@as(usize, 0), d.len);
}

test "two frames in one read, and an oversize length" {
    var d: Decoder = .{};
    var wire: [64]u8 = undefined;
    var n = encode(&wire, 'E', "a");
    n += encode(wire[n..], 'U', "bc");
    _ = d.feed(wire[0..n]);
    try std.testing.expectEqualStrings("Ea", (try d.next()).?);
    d.consume();
    try std.testing.expectEqualStrings("Ubc", (try d.next()).?);
    d.consume();
    _ = d.feed(&.{ 0xff, 0xff });
    try std.testing.expectError(error.FrameTooLarge, d.next());
}
