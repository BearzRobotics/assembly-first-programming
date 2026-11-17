// 2.9: Linux interfaces that are files and ioctls. /proc/self describes this process; ioctl(2) asks a device a question.
const std = @import("std");
const linux = std.os.linux;
const sys = @import("sys");
const pr = @import("pr.zig");

pub fn main() !void {
    const fd = try sys.open("/proc/self/status", .{ .ACCMODE = .RDONLY }, 0);
    defer sys.close(fd);
    var buf: [4096]u8 = undefined;
    const n = try sys.read(fd, &buf);
    var lines = std.mem.splitScalar(u8, buf[0..n], '\n');
    while (lines.next()) |l| {
        if (std.mem.startsWith(u8, l, "Name:") or std.mem.startsWith(u8, l, "Threads:"))
            pr.print("{s}\n", .{l});
    }
    // TIOCGWINSZ asks a terminal for its size. When standard output is a pipe or a file, the kernel says ENOTTY.
    var ws: std.posix.winsize = undefined;
    const rc = linux.ioctl(1, linux.T.IOCGWINSZ, @intFromPtr(&ws));
    if (sys.check(rc)) |_| {
        pr.print("stdout is a terminal, {d} columns\n", .{ws.col});
    } else |e| pr.print("ioctl(TIOCGWINSZ) on stdout: {s}\n", .{@errorName(e)});
}
