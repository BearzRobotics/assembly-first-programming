//! Exercise 1: a bigger pipe. F_SETPIPE_SZ asks for a new capacity (rounded up to a power of two of pages); an unprivileged
//! process may go up to /proc/sys/fs/pipe-max-size.
const std = @import("std");
const fdpass = @import("fdpass");
const sys = fdpass.sys;
const linux = sys.linux;

const F_SETPIPE_SZ = 1031;
const F_GETPIPE_SZ = 1032;

pub fn main() !void {
    var fds: [2]i32 = undefined;
    _ = try sys.check(linux.pipe2(&fds, .{ .NONBLOCK = true, .CLOEXEC = true }));
    const before = try sys.check(linux.fcntl(fds[1], F_GETPIPE_SZ, 0));
    const got = try sys.check(linux.fcntl(fds[1], F_SETPIPE_SZ, 1 << 20));
    var chunk: [4096]u8 = @splat('x');
    var total: usize = 0;
    while (true) {
        const n = sys.write(fds[1], &chunk) catch break; // EAGAIN: full
        total += n;
    }
    sys.print("default {d}, requested 1048576, now {d}, filled {d}\n", .{ before, got, total });
}
