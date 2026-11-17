//! Socket helpers built on sys.zig: IPv4 addresses, TCP listen/connect, non-blocking mode, poll.
const std = @import("std");
pub const sys = @import("sys.zig");
const linux = sys.linux;

pub const Ip4 = [4]u8;
pub const Addr = linux.sockaddr.in;

pub fn addr(ip: Ip4, port: u16) Addr {
    return .{ .port = std.mem.nativeToBig(u16, port), .addr = @bitCast(ip) };
}

pub fn parseIp4(s: []const u8) !Ip4 {
    var out: Ip4 = undefined;
    var it = std.mem.splitScalar(u8, s, '.');
    var n: usize = 0;
    while (it.next()) |part| : (n += 1) {
        if (n == 4) return error.Invalid;
        out[n] = std.fmt.parseInt(u8, part, 10) catch return error.Invalid;
    }
    if (n != 4) return error.Invalid;
    return out;
}

pub fn socket(kind: u32) !i32 {
    return @intCast(try sys.check(linux.socket(linux.AF.INET, kind | linux.SOCK.CLOEXEC, 0)));
}

pub fn bind(fd: i32, a: *const Addr) !void {
    _ = try sys.check(linux.bind(fd, @ptrCast(a), @sizeOf(Addr)));
}

pub fn connect(fd: i32, a: *const Addr) !void {
    _ = try sys.check(linux.connect(fd, a, @sizeOf(Addr)));
}

pub fn setReuse(fd: i32) !void {
    const one: i32 = 1;
    _ = try sys.check(linux.setsockopt(fd, linux.SOL.SOCKET, linux.SO.REUSEADDR, std.mem.asBytes(&one), 4));
}

/// A listening TCP socket on 127.0.0.1:port (port 0: the kernel picks one; see `localPort`).
pub fn listen(port: u16, backlog: u32) !i32 {
    const fd = try socket(linux.SOCK.STREAM);
    errdefer sys.close(fd);
    try setReuse(fd);
    try bind(fd, &addr(.{ 127, 0, 0, 1 }, port));
    _ = try sys.check(linux.listen(fd, backlog));
    return fd;
}

pub fn dial(ip: Ip4, port: u16) !i32 {
    const fd = try socket(linux.SOCK.STREAM);
    errdefer sys.close(fd);
    try connect(fd, &addr(ip, port));
    return fd;
}

pub fn localPort(fd: i32) !u16 {
    var a: Addr = undefined;
    var len: linux.socklen_t = @sizeOf(Addr);
    _ = try sys.check(linux.getsockname(fd, @ptrCast(&a), &len));
    return std.mem.bigToNative(u16, a.port);
}

pub fn setNonblock(fd: i32) !void {
    const flags = try sys.check(linux.fcntl(fd, linux.F.GETFL, 0));
    const nb: usize = @as(u32, @bitCast(linux.O{ .NONBLOCK = true }));
    _ = try sys.check(linux.fcntl(fd, linux.F.SETFL, flags | nb));
}

/// Wait until fd is readable; false on timeout (timeout_ms < 0: forever).
pub fn waitReadable(fd: i32, timeout_ms: i32) !bool {
    var p = [1]linux.pollfd{.{ .fd = fd, .events = linux.POLL.IN }};
    const n = try sys.check(linux.poll(&p, 1, timeout_ms));
    return n > 0;
}

pub fn recv(fd: i32, buf: []u8) !usize {
    return sys.check(linux.recvfrom(fd, buf.ptr, buf.len, 0, null, null));
}

pub fn send(fd: i32, bytes: []const u8) !usize {
    return sys.check(linux.sendto(fd, bytes.ptr, bytes.len, linux.MSG.NOSIGNAL, null, 0));
}

pub fn sendAll(fd: i32, bytes: []const u8) !void {
    var off: usize = 0;
    while (off < bytes.len) off += try send(fd, bytes[off..]);
}

test "ip parsing and address layout" {
    const ip = try parseIp4("127.0.0.1");
    try std.testing.expectEqualSlices(u8, &.{ 127, 0, 0, 1 }, &ip);
    try std.testing.expectError(error.Invalid, parseIp4("1.2.3"));
    try std.testing.expectError(error.Invalid, parseIp4("1.2.3.256"));
    const a = addr(ip, 19500);
    const raw = std.mem.asBytes(&a);
    try std.testing.expectEqualSlices(u8, &.{ 2, 0, 0x4c, 0x2c, 127, 0, 0, 1 }, raw[0..8]);
}
