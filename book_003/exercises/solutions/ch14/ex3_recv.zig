//! Exercise 3, the receiver: listen on a UNIX socket path, accept one client, receive a descriptor, read the file.
const std = @import("std");
const fdpass = @import("fdpass");
const sys = fdpass.sys;
const linux = sys.linux;

pub fn main(init: std.process.Init) !void {
    var it = init.minimal.args.iterate();
    _ = it.next();
    const path = it.next() orelse sys.exit(2);
    var a: linux.sockaddr.un = .{ .path = @splat(0) };
    @memcpy(a.path[0..path.len], path);
    const len: u32 = @intCast(@sizeOf(linux.sa_family_t) + path.len + 1);
    const l: i32 = @intCast(try sys.check(linux.socket(linux.AF.UNIX, linux.SOCK.STREAM | linux.SOCK.CLOEXEC, 0)));
    _ = try sys.check(linux.bind(l, @ptrCast(&a), len));
    _ = try sys.check(linux.listen(l, 1));
    sys.print("listening\n", .{});
    const c: i32 = @intCast(try sys.check(linux.accept4(l, null, null, linux.SOCK.CLOEXEC)));
    const fd = try fdpass.recvFd(c);
    var buf: [128]u8 = undefined;
    const n = try sys.read(fd, &buf);
    sys.print("received a descriptor from an unrelated process; the file says: {s}\n", .{buf[0..n]});
    _ = linux.unlink(path.ptr);
}
