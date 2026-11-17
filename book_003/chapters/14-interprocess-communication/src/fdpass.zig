//! Passing an open file descriptor to another process over a UNIX socket (SCM_RIGHTS).
//! The receiver gets a NEW descriptor number that refers to the same open file; the file's path is not needed
//! and the receiver need not have permission to open it.
const std = @import("std");
pub const sys = @import("sys.zig");
const linux = sys.linux;

const SOL_SOCKET = 1;
const SCM_RIGHTS = 1;
const cmsg_space = 24; // CMSG_SPACE(sizeof(int)): a 16-byte header plus 4 bytes of data, padded to 8

pub fn sendFd(sock: i32, fd: i32) !void {
    var byte = [1]u8{'F'}; // at least one byte of ordinary data must travel with the descriptor
    var iov = [1]std.posix.iovec_const{.{ .base = &byte, .len = 1 }};
    var ctl: [cmsg_space]u8 align(8) = @splat(0);
    const hdr: *linux.cmsghdr = @ptrCast(&ctl);
    hdr.* = .{ .len = 16 + 4, .level = SOL_SOCKET, .type = SCM_RIGHTS };
    std.mem.writeInt(i32, ctl[16..20], fd, .little);
    const msg: linux.msghdr_const = .{
        .name = null,
        .namelen = 0,
        .iov = &iov,
        .iovlen = 1,
        .control = &ctl,
        .controllen = cmsg_space,
        .flags = 0,
    };
    _ = try sys.check(linux.sendmsg(sock, &msg, 0));
}

pub fn recvFd(sock: i32) !i32 {
    var byte: [1]u8 = undefined;
    var iov = [1]std.posix.iovec{.{ .base = &byte, .len = 1 }};
    var ctl: [cmsg_space]u8 align(8) = @splat(0);
    var msg: linux.msghdr = .{
        .name = null,
        .namelen = 0,
        .iov = &iov,
        .iovlen = 1,
        .control = &ctl,
        .controllen = cmsg_space,
        .flags = 0,
    };
    _ = try sys.check(linux.recvmsg(sock, &msg, 0));
    const hdr: *const linux.cmsghdr = @ptrCast(&ctl);
    if (msg.controllen < 20 or hdr.level != SOL_SOCKET or hdr.type != SCM_RIGHTS) return error.NoDescriptor;
    return std.mem.readInt(i32, ctl[16..20], .little);
}

pub fn main(init: std.process.Init) !void {
    var it = init.minimal.args.iterate();
    _ = it.next();
    const path = it.next() orelse sys.exit(2); // a file the parent will create and pass on
    const fd: i32 = @intCast(try sys.check(linux.open(path.ptr, .{ .ACCMODE = .RDWR, .CREAT = true, .TRUNC = true, .CLOEXEC = true }, 0o600)));
    _ = try sys.write(fd, "secret from the parent");
    _ = try sys.check(linux.lseek(fd, 0, linux.SEEK.SET)); // rewind: both processes will share one file offset

    var sp: [2]i32 = undefined;
    _ = try sys.check(linux.socketpair(linux.AF.UNIX, linux.SOCK.STREAM | linux.SOCK.CLOEXEC, 0, &sp));
    const pid = try sys.fork();
    if (pid == 0) {
        sys.close(fd); // the child inherits nothing it needs: it gets the descriptor over the socket
        const got = recvFd(sp[1]) catch sys.exit(1);
        var buf: [64]u8 = undefined;
        const n = sys.read(got, &buf) catch sys.exit(1);
        sys.print("child received a descriptor and read: {s}\n", .{buf[0..n]});
        sys.exit(0);
    }
    try sendFd(sp[0], fd);
    const st = try sys.waitFor(pid);
    sys.print("child exit status {d}\n", .{sys.exitCode(st).?});
    // one open file, two descriptors: the child's read moved the offset the parent sees
    const off = try sys.check(linux.lseek(fd, 0, linux.SEEK.CUR));
    sys.print("the parent's file offset is now {d}: the descriptor is the same open file, not a copy\n", .{off});
    _ = linux.unlink(path.ptr);
}
