const std = @import("std");
const linux = std.os.linux;
pub fn main(init: std.process.Init) !void {
    var buf: [1024]u8 = undefined;
    var w = std.Io.File.stdout().writer(init.io, &buf);
    inline for (.{ "read", "write", "open", "close", "mmap", "munmap", "clone", "fork", "execve", "exit_group", "socket", "epoll_wait", "openat", "getrandom", "pidfd_open", "io_uring_setup" }) |n| {
        try w.interface.print("{s} {d}\n", .{ n, @backingInt(@field(linux.SYS, n)) });
    }
    try w.interface.flush();
}
