//! DNS over UDP (RFC 1035): build an A query, parse a response, and the pieces a tiny server needs.
//! Header: id, flags, qdcount, ancount, nscount, arcount (six big-endian u16). A name is a sequence of
//! length-prefixed labels ending in a 0 byte; a 2-byte pointer (top bits 11) may replace the rest of a name.
const std = @import("std");

pub const Answer = struct { ip: [4]u8, ttl: u32 };
pub const Reply = struct { id: u16, rcode: u4, answers: [8]Answer, count: usize };

pub fn buildQuery(out: []u8, id: u16, name: []const u8) !usize {
    std.mem.writeInt(u16, out[0..2], id, .big);
    std.mem.writeInt(u16, out[2..4], 0x0100, .big); // recursion desired
    std.mem.writeInt(u16, out[4..6], 1, .big); // one question
    @memset(out[6..12], 0);
    var i: usize = 12;
    i += try writeName(out[i..], name);
    std.mem.writeInt(u16, out[i..][0..2], 1, .big); // type A
    std.mem.writeInt(u16, out[i + 2 ..][0..2], 1, .big); // class IN
    return i + 4;
}

pub fn writeName(out: []u8, name: []const u8) !usize {
    var i: usize = 0;
    var it = std.mem.splitScalar(u8, name, '.');
    while (it.next()) |label| {
        if (label.len == 0 or label.len > 63) return error.BadName;
        if (i + 1 + label.len + 1 > out.len) return error.BadName;
        out[i] = @intCast(label.len);
        @memcpy(out[i + 1 ..][0..label.len], label);
        i += 1 + label.len;
    }
    out[i] = 0;
    return i + 1;
}

/// Skip a (possibly compressed) name starting at pos; returns the position after it.
pub fn skipName(msg: []const u8, pos: usize) !usize {
    var i = pos;
    while (true) {
        if (i >= msg.len) return error.Truncated;
        const b = msg[i];
        if (b == 0) return i + 1;
        if (b & 0xc0 == 0xc0) return i + 2; // a pointer ends the name
        i += 1 + b;
    }
}

pub fn parseReply(msg: []const u8) !Reply {
    if (msg.len < 12) return error.Truncated;
    var r: Reply = .{
        .id = std.mem.readInt(u16, msg[0..2], .big),
        .rcode = @intCast(std.mem.readInt(u16, msg[2..4], .big) & 0xf),
        .answers = undefined,
        .count = 0,
    };
    const qd = std.mem.readInt(u16, msg[4..6], .big);
    const an = std.mem.readInt(u16, msg[6..8], .big);
    var pos: usize = 12;
    for (0..qd) |_| {
        pos = try skipName(msg, pos);
        pos += 4;
    }
    for (0..an) |_| {
        pos = try skipName(msg, pos);
        if (pos + 10 > msg.len) return error.Truncated;
        const rtype = std.mem.readInt(u16, msg[pos..][0..2], .big);
        const ttl = std.mem.readInt(u32, msg[pos + 4 ..][0..4], .big);
        const rdlen = std.mem.readInt(u16, msg[pos + 8 ..][0..2], .big);
        pos += 10;
        if (pos + rdlen > msg.len) return error.Truncated;
        if (rtype == 1 and rdlen == 4 and r.count < r.answers.len) {
            r.answers[r.count] = .{ .ip = msg[pos..][0..4].*, .ttl = ttl };
            r.count += 1;
        }
        pos += rdlen;
    }
    return r;
}

test "query layout" {
    var buf: [64]u8 = undefined;
    const n = try buildQuery(&buf, 0x1234, "example.test");
    try std.testing.expectEqual(@as(usize, 12 + 1 + 7 + 1 + 4 + 1 + 4), n);
    try std.testing.expectEqualSlices(u8, &.{ 0x12, 0x34, 0x01, 0x00, 0, 1, 0, 0, 0, 0, 0, 0 }, buf[0..12]);
    try std.testing.expectEqual(@as(u8, 7), buf[12]);
}

test "parse a reply with a compression pointer" {
    var buf: [128]u8 = undefined;
    var n = try buildQuery(&buf, 7, "a.test");
    buf[2] = 0x81; // response, recursion desired
    buf[3] = 0x80; // recursion available
    buf[7] = 1; // one answer
    buf[n] = 0xc0;
    buf[n + 1] = 12; // pointer to the question name
    std.mem.writeInt(u16, buf[n + 2 ..][0..2], 1, .big);
    std.mem.writeInt(u16, buf[n + 4 ..][0..2], 1, .big);
    std.mem.writeInt(u32, buf[n + 6 ..][0..4], 60, .big);
    std.mem.writeInt(u16, buf[n + 10 ..][0..2], 4, .big);
    @memcpy(buf[n + 12 ..][0..4], &[4]u8{ 10, 1, 2, 3 });
    n += 16;
    const r = try parseReply(buf[0..n]);
    try std.testing.expectEqual(@as(usize, 1), r.count);
    try std.testing.expectEqualSlices(u8, &.{ 10, 1, 2, 3 }, &r.answers[0].ip);
    try std.testing.expectEqual(@as(u32, 60), r.answers[0].ttl);
}
