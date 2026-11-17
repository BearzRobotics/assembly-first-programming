//! Exercise 3, the sender: open FILE, connect to the receiver's socket PATH, pass the descriptor.
const std = @import("std");
const fdpass = @import("fdpass");
const sys = fdpass.sys;
const linux = sys.linux;

pub fn main(init: std.process.Init) !void {
    var it = init.minimal.args.iterate();
    _ = it.next();
    const sock = it.next() orelse sys.exit(2);
    const file = it.next() orelse sys.exit(2);
    const fd: i32 = @intCast(try sys.check(linux.open(file.ptr, .{ .ACCMODE = .RDONLY }, 0)));
    var a: linux.sockaddr.un = .{ .path = @splat(0) };
    @memcpy(a.path[0..sock.len], sock);
    const len: u32 = @intCast(@sizeOf(linux.sa_family_t) + sock.len + 1);
    const c: i32 = @intCast(try sys.check(linux.socket(linux.AF.UNIX, linux.SOCK.STREAM | linux.SOCK.CLOEXEC, 0)));
    _ = try sys.check(linux.connect(c, &a, len));
    try fdpass.sendFd(c, fd);
}
