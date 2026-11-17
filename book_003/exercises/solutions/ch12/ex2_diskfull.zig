//! Exercise 2: /dev/full as a test tool. A program that writes output must notice that the write failed, say so on standard error,
//! and exit with a non-zero status; "it printed nothing wrong" is not enough. This one writes a line to the path it is given.
const std = @import("std");
const sys = @import("sys");

pub fn main(init: std.process.Init) !u8 {
    const args = try init.minimal.args.toSlice(init.arena.allocator());
    const fd = try sys.open(args[1], .{ .ACCMODE = .WRONLY }, 0);
    defer sys.close(fd);
    sys.writeAll(fd, "some output\n") catch |e| {
        var buf: [128]u8 = undefined;
        var ew = std.Io.File.stderr().writer(init.io, &buf);
        try ew.interface.print("write failed: {s}\n", .{@errorName(e)});
        try ew.interface.flush();
        return 1;
    };
    return 0;
}
