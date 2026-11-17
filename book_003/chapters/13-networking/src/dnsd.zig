//! A tiny authoritative DNS server on UDP 127.0.0.1:PORT for the chapter's lab. It knows two names:
//!   example.test -> 10.1.2.3 (ttl 60)     mail.example.test -> 10.1.2.4 (ttl 300)
//! Anything else gets rcode 3 (NXDOMAIN). Runs until killed. `dnsd PORT --silent` reads queries and never answers.
const std = @import("std");
const sys = @import("sys.zig");
const net = @import("net.zig");
const dns = @import("dns.zig");
const linux = sys.linux;

const Record = struct { name: []const u8, ip: [4]u8, ttl: u32 };
const records = [_]Record{
    .{ .name = "example.test", .ip = .{ 10, 1, 2, 3 }, .ttl = 60 },
    .{ .name = "mail.example.test", .ip = .{ 10, 1, 2, 4 }, .ttl = 300 },
};

/// Build the response for query[0..n] into out; returns its length.
pub fn respond(query: []const u8, out: []u8) !usize {
    if (query.len < 17) return error.Truncated;
    var name_buf: [256]u8 = undefined;
    var name_len: usize = 0;
    var pos: usize = 12;
    while (true) { // read the question name (queries carry no pointers)
        if (pos >= query.len) return error.Truncated;
        const l = query[pos];
        if (l == 0) break;
        if (l & 0xc0 != 0 or pos + 1 + l >= query.len or name_len + l + 1 > name_buf.len) return error.Truncated;
        if (name_len > 0) {
            name_buf[name_len] = '.';
            name_len += 1;
        }
        @memcpy(name_buf[name_len..][0..l], query[pos + 1 ..][0..l]);
        name_len += l;
        pos += 1 + l;
    }
    const qend = pos + 1 + 4;
    if (qend > query.len) return error.Truncated;
    var found: ?Record = null;
    for (records) |r| if (std.ascii.eqlIgnoreCase(r.name, name_buf[0..name_len])) {
        found = r;
    };
    @memcpy(out[0..qend], query[0..qend]);
    out[2] = 0x81; // QR, RD
    out[3] = if (found != null) 0x80 else 0x83; // RA, rcode 0 or 3
    out[7] = if (found != null) 1 else 0; // ancount
    @memset(out[8..12], 0);
    var n = qend;
    if (found) |r| {
        out[n] = 0xc0;
        out[n + 1] = 12; // pointer to the name in the question
        std.mem.writeInt(u16, out[n + 2 ..][0..2], 1, .big);
        std.mem.writeInt(u16, out[n + 4 ..][0..2], 1, .big);
        std.mem.writeInt(u32, out[n + 6 ..][0..4], r.ttl, .big);
        std.mem.writeInt(u16, out[n + 10 ..][0..2], 4, .big);
        @memcpy(out[n + 12 ..][0..4], &r.ip);
        n += 16;
    }
    return n;
}

pub fn main(init: std.process.Init) !void {
    var args = init.minimal.args.iterate();
    _ = args.next();
    const port = std.fmt.parseInt(u16, args.next() orelse "19530", 10) catch 19530;
    const silent = if (args.next()) |a| std.mem.eql(u8, a, "--silent") else false;
    const fd = try net.socket(linux.SOCK.DGRAM);
    try net.bind(fd, &net.addr(.{ 127, 0, 0, 1 }, port));
    sys.print("dnsd listening on 127.0.0.1:{d} (udp)\n", .{port});
    var q: [512]u8 = undefined;
    var out: [512]u8 = undefined;
    while (true) {
        var from: net.Addr = undefined;
        var flen: linux.socklen_t = @sizeOf(net.Addr);
        const n = sys.check(linux.recvfrom(fd, &q, q.len, 0, @ptrCast(&from), &flen)) catch continue;
        if (silent) continue;
        const m = respond(q[0..n], &out) catch continue;
        _ = linux.sendto(fd, &out, m, 0, @ptrCast(&from), flen);
    }
}

test "known and unknown names" {
    var q: [64]u8 = undefined;
    var out: [512]u8 = undefined;
    var n = try dns.buildQuery(&q, 9, "Example.Test");
    var m = try respond(q[0..n], &out);
    var r = try dns.parseReply(out[0..m]);
    try std.testing.expectEqual(@as(u4, 0), r.rcode);
    try std.testing.expectEqualSlices(u8, &.{ 10, 1, 2, 3 }, &r.answers[0].ip);
    n = try dns.buildQuery(&q, 10, "nope.test");
    m = try respond(q[0..n], &out);
    r = try dns.parseReply(out[0..m]);
    try std.testing.expectEqual(@as(u4, 3), r.rcode);
    try std.testing.expectEqual(@as(usize, 0), r.count);
}
