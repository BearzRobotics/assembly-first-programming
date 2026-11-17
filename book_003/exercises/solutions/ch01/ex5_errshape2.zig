// Exercise 5: another failing call, open("/nonexistent/file"), at two levels.
const std = @import("std");
const linux = std.os.linux;

extern "c" fn open(path: [*:0]const u8, flags: c_int, ...) c_int;

pub fn main(init: std.process.Init) !void {
    const raw: usize = linux.open("/nonexistent/file", .{ .ACCMODE = .RDONLY }, 0);
    const via_libc: c_int = open("/nonexistent/file", 0);
    const err: c_int = std.c._errno().*;
    var buf: [256]u8 = undefined;
    var w = std.Io.File.stdout().writer(init.io, &buf);
    try w.interface.print("raw system call returned {d}\n", .{@as(isize, @bitCast(raw))});
    try w.interface.print("C library returned {d}, errno {d} ({s})\n", .{ via_libc, err, @tagName(linux.errno(raw)) });
    try w.interface.flush();
}
