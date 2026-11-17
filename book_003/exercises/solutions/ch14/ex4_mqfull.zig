//! Exercise 4: how many messages does a default queue hold? Compare with /proc/sys/fs/mqueue/msg_max.
const std = @import("std");
const fdpass = @import("fdpass");
const sys = fdpass.sys;
const linux = sys.linux;

pub fn main() !void {
    const name = "book3-ch14-ex4";
    _ = linux.syscall1(.mq_unlink, @intFromPtr(name));
    // attr = NULL: the kernel uses the defaults (msg_max and msgsize_default from /proc/sys/fs/mqueue)
    const flags: u32 = @bitCast(linux.O{ .ACCMODE = .RDWR, .CREAT = true, .NONBLOCK = true });
    const q = try sys.check(linux.syscall4(.mq_open, @intFromPtr(name), flags, 0o600, 0));
    defer _ = linux.syscall1(.mq_unlink, @intFromPtr(name));
    var sent: u32 = 0;
    while (true) : (sent += 1) {
        const rc = linux.syscall5(.mq_timedsend, q, @intFromPtr("m"), 1, 0, 0);
        if (linux.errno(rc) != .SUCCESS) break;
    }
    var buf: [32]u8 = undefined;
    const fd: i32 = @intCast(try sys.check(linux.open("/proc/sys/fs/mqueue/msg_max", .{}, 0)));
    const n = try sys.read(fd, &buf);
    const max = try std.fmt.parseInt(u32, std.mem.trim(u8, buf[0..n], " \n"), 10);
    sys.print("{d} messages accepted, then EAGAIN; /proc/sys/fs/mqueue/msg_max says {d}\n", .{ sent, max });
}
