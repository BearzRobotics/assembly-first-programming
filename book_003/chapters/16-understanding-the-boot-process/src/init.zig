//! /init for the initial RAM filesystem: the first user-space program the Linux kernel starts (process id 1).
//! A static Linux executable with no libc: it speaks to the kernel with raw system calls (std.os.linux), which is all
//! a program needs when there is no C library and no files but this one.
const std = @import("std");
const linux = std.os.linux;

fn say(comptime fmt: []const u8, args: anytype) void {
    var buf: [256]u8 = undefined;
    const s = std.fmt.bufPrint(&buf, fmt, args) catch return;
    _ = linux.write(1, s.ptr, s.len);
}

pub fn main() noreturn {
    say("init: hello from user space, pid {d}\n", .{linux.getpid()});

    // what the boot loader handed the kernel: /proc/cmdline (mount /proc first: nothing is mounted yet)
    _ = linux.mkdir("/proc", 0o555);
    const rc = linux.mount("proc", "/proc", "proc", 0, 0);
    say("init: mount /proc -> {d}\n", .{@as(isize, @bitCast(rc))});
    const fd = linux.open("/proc/cmdline", .{ .ACCMODE = .RDONLY }, 0);
    if (@as(isize, @bitCast(fd)) >= 0) {
        var buf: [256]u8 = undefined;
        const n = linux.read(@intCast(fd), &buf, buf.len);
        const line = std.mem.trimEnd(u8, buf[0..n], "\n");
        say("init: kernel command line: {s}\n", .{line});
    }

    say("init: powering off\n", .{});
    _ = linux.reboot(.MAGIC1, .MAGIC2, .POWER_OFF, null);
    while (true) {}
}
