//! Exercise 4: how many bytes does the kernel accept for a peer that never reads?
const std = @import("std");
const net = @import("net");
const sys = net.sys;
const linux = sys.linux;

pub fn main() !void {
    const lfd = try net.listen(0, 1);
    const port = try net.localPort(lfd);
    const c = try net.dial(.{ 127, 0, 0, 1 }, port);
    const s: i32 = @intCast(try sys.check(linux.accept4(lfd, null, null, linux.SOCK.CLOEXEC)));
    _ = s; // accepted, and never read
    try net.setNonblock(c);
    var chunk: [4096]u8 = @splat('x');
    var total: usize = 0;
    while (true) {
        const n = net.send(c, &chunk) catch |e| switch (e) {
            error.WouldBlock => break,
            else => return e,
        };
        total += n;
    }
    sys.print("send returned EAGAIN after {d} bytes\n", .{total});
}
