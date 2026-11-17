//! pr.zig: print without the standard library's I/O interface: format into a stack buffer, then one write(2) through sys.zig.
//! Safe to use in a child process after fork (no shared state) and every call is exactly one system call.
const std = @import("std");
const sys = @import("sys");

pub fn print(comptime fmt: []const u8, args: anytype) void {
    var buf: [1024]u8 = undefined;
    const s = std.fmt.bufPrint(&buf, fmt, args) catch buf[0..];
    sys.writeAll(1, s) catch {};
}
