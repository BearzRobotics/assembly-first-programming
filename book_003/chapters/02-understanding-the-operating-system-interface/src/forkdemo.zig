// 2.4: a process is its own address space. fork(2) copies it; the copies then diverge.
// Part 1: the child changes a variable, the parent does not see it.
// Part 2: parent and child share ONE open file description, hence one file offset: their writes do not overwrite each other.
const std = @import("std");
const linux = std.os.linux;
const sys = @import("sys");
const pr = @import("pr.zig");

fn wait(pid: usize) u32 {
    var status: i32 = 0;
    _ = linux.waitpid(@intCast(pid), &status, 0);
    return @bitCast(status);
}

pub fn main() !void {
    var x: i32 = 1;
    const pid = linux.fork();
    if (pid == 0) { // the child
        x = 2;
        pr.print("child:  x = {d}\n", .{x});
        linux.exit_group(0);
    }
    const st = wait(pid);
    pr.print("parent: x = {d} (child exited with status {d})\n", .{ x, linux.W.EXITSTATUS(st) });

    const fd = try sys.open("shared.txt", .{ .ACCMODE = .RDWR, .CREAT = true, .TRUNC = true }, 0o600);
    defer sys.close(fd);
    const pid2 = linux.fork();
    if (pid2 == 0) {
        sys.writeAll(fd, "from the child\n") catch {};
        linux.exit_group(0);
    }
    _ = wait(pid2);
    try sys.writeAll(fd, "from the parent\n");
    _ = linux.lseek(fd, 0, 0);
    var buf: [128]u8 = undefined;
    const n = try sys.read(fd, &buf);
    pr.print("shared.txt holds:\n{s}", .{buf[0..n]});
    _ = linux.unlink("shared.txt");
}
