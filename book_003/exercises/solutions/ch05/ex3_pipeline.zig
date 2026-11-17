//! Exercise 3: the shell's `echo hello | tr a-z A-Z`, built from fork, pipe, dup2 and execve.
const std = @import("std");
const linux = std.os.linux;

fn spawn(path: [*:0]const u8, argv: [*:null]const ?[*:0]const u8, in_fd: i32, out_fd: i32, close_fd: [2]i32) linux.pid_t {
    const pid: linux.pid_t = @intCast(linux.fork());
    if (pid != 0) return pid;
    if (in_fd >= 0) _ = linux.dup2(in_fd, 0);
    if (out_fd >= 0) _ = linux.dup2(out_fd, 1);
    for (close_fd) |fd| if (fd >= 0) {
        _ = linux.close(fd); // the originals: every copy of the write end must go, or the reader never sees end-of-file
    };
    const envp: [*:null]const ?[*:0]const u8 = &.{null};
    _ = linux.execve(path, argv, envp);
    linux.exit_group(127);
}

pub fn main(init: std.process.Init) !void {
    _ = init;
    var p: [2]i32 = undefined;
    _ = linux.pipe2(&p, .{});
    const left = spawn("/bin/echo", &.{ "echo", "hello", null }, -1, p[1], p);
    const right = spawn("/usr/bin/tr", &.{ "tr", "a-z", "A-Z", null }, p[0], -1, p);
    _ = linux.close(p[0]);
    _ = linux.close(p[1]);
    var st: i32 = 0;
    _ = linux.wait4(left, &st, 0, null);
    _ = linux.wait4(right, &st, 0, null);
}
