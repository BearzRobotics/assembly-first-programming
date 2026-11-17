//! TCP is a byte stream, UDP keeps message boundaries. Everything happens in one process over 127.0.0.1.
const std = @import("std");
const sys = @import("sys.zig");
const net = @import("net.zig");
const linux = sys.linux;

const FIONREAD = 0x541b; // x86-64 value of the ioctl that reports how many bytes can be read

fn queued(fd: i32) usize {
    var n: i32 = 0;
    _ = linux.ioctl(fd, FIONREAD, @intFromPtr(&n));
    return @intCast(n);
}

fn waitQueued(fd: i32, want: usize) void {
    var tries: u32 = 0;
    while (queued(fd) < want and tries < 200) : (tries += 1) sys.sleepMs(5);
}

fn tcp() !void {
    const lfd = try net.listen(0, 4);
    const port = try net.localPort(lfd);
    const c = try net.dial(.{ 127, 0, 0, 1 }, port);
    const s: i32 = @intCast(try sys.check(linux.accept4(lfd, null, null, linux.SOCK.CLOEXEC)));
    // Nagle's algorithm may hold small segments back; switch it off so all three go out at once.
    const one: i32 = 1;
    _ = try sys.check(linux.setsockopt(c, linux.IPPROTO.TCP, linux.TCP.NODELAY, std.mem.asBytes(&one), 4));
    for ([_][]const u8{ "ab", "cd", "ef" }) |piece| _ = try net.send(c, piece);
    waitQueued(s, 6);
    var buf: [64]u8 = undefined;
    const n = try net.recv(s, &buf);
    sys.print("tcp: 3 sends of 2 bytes, 1 recv got {d} bytes: {s}\n", .{ n, buf[0..n] });
    sys.close(c);
    sys.close(s);
    sys.close(lfd);
}

fn udp() !void {
    const r = try net.socket(linux.SOCK.DGRAM);
    try net.bind(r, &net.addr(.{ 127, 0, 0, 1 }, 0));
    var ra: net.Addr = undefined;
    var rl: linux.socklen_t = @sizeOf(net.Addr);
    _ = try sys.check(linux.getsockname(r, @ptrCast(&ra), &rl));
    const w = try net.socket(linux.SOCK.DGRAM);
    for ([_][]const u8{ "ab", "cd", "ef" }) |piece| {
        _ = try sys.check(linux.sendto(w, piece.ptr, piece.len, 0, @ptrCast(&ra), @sizeOf(net.Addr)));
    }
    var buf: [64]u8 = undefined;
    for (0..3) |i| {
        const n = try net.recv(r, &buf);
        sys.print("udp: recv {d} got {d} bytes: {s}\n", .{ i + 1, n, buf[0..n] });
    }
    // a datagram larger than the buffer is cut, and the rest is gone
    _ = try sys.check(linux.sendto(w, "xyz", 3, 0, @ptrCast(&ra), @sizeOf(net.Addr)));
    var one: [1]u8 = undefined;
    const n = try net.recv(r, &one);
    sys.print("udp: 3-byte datagram, 1-byte buffer: got {d} byte: {s}; more to read: {}\n", .{ n, one[0..n], try net.waitReadable(r, 50) });
    sys.close(r);
    sys.close(w);
}

pub fn main() !void {
    try tcp();
    try udp();
}
