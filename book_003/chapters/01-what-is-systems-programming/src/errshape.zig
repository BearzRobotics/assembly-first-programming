// System interfaces: the same failing call (write to descriptor 99, which is not open) seen at two levels.
// The kernel returns -errno in the result register; the C library turns that into -1 plus the thread's errno.
const std = @import("std");
const linux = std.os.linux;

extern "c" fn write(fd: c_int, buf: [*]const u8, count: usize) isize;

pub fn main(init: std.process.Init) !void {
    const raw: usize = linux.write(99, "x", 1);
    const via_libc: isize = write(99, "x", 1);
    const err: c_int = std.c._errno().*;
    var buf: [256]u8 = undefined;
    var w = std.Io.File.stdout().writer(init.io, &buf);
    try w.interface.print("raw system call returned {d}\n", .{@as(isize, @bitCast(raw))});
    try w.interface.print("C library returned {d}, errno {d} ({s})\n", .{ via_libc, err, @tagName(linux.errno(raw)) });
    try w.interface.flush();
}
