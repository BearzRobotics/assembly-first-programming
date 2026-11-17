// 2.2: a system call is a NUMBER. Zig's std.os.linux.SYS is the x86-64 table (the same numbers as syscall_64.tbl).
// uname(2) then shows the kernel answering through the raw interface, with no C library.
const std = @import("std");
const linux = std.os.linux;
const pr = @import("pr.zig");

pub fn main() void {
    pr.print("write = {d}, getpid = {d}, openat = {d}, exit_group = {d}\n", .{
        @intFromEnum(linux.SYS.write), @intFromEnum(linux.SYS.getpid), @intFromEnum(linux.SYS.openat), @intFromEnum(linux.SYS.exit_group),
    });
    var u: linux.utsname = undefined;
    _ = linux.uname(&u);
    pr.print("sysname = {s}, machine = {s}\n", .{ std.mem.sliceTo(&u.sysname, 0), std.mem.sliceTo(&u.machine, 0) });
}
