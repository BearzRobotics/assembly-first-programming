//! Documentation exercise: MSG_TRUNC makes recv report the real datagram length even when the buffer is smaller.
const std = @import("std");
const net = @import("net");
const sys = net.sys;
const linux = sys.linux;

pub fn main() !void {
    const r = try net.socket(linux.SOCK.DGRAM);
    try net.bind(r, &net.addr(.{ 127, 0, 0, 1 }, 0));
    var ra: net.Addr = undefined;
    var rl: linux.socklen_t = @sizeOf(net.Addr);
    _ = try sys.check(linux.getsockname(r, @ptrCast(&ra), &rl));
    const w = try net.socket(linux.SOCK.DGRAM);
    _ = try sys.check(linux.sendto(w, "abcdef", 6, 0, @ptrCast(&ra), @sizeOf(net.Addr)));
    var one: [1]u8 = undefined;
    const n = try sys.check(linux.recvfrom(r, &one, one.len, linux.MSG.TRUNC, null, null));
    sys.print("buffer 1 byte, datagram 6 bytes, recv with MSG_TRUNC returned {d}\n", .{n});
}
