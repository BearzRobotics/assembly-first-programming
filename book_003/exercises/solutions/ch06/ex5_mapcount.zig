//! Exercise 5: count the lines of a file by mapping it, with no read() calls.
const std = @import("std");
const linux = std.os.linux;
const lib = @import("lib");
const sys = lib.sys;

pub fn main(init: std.process.Init) !void {
    var obuf: [1024]u8 = undefined;
    var ow = std.Io.File.stdout().writer(init.io, &obuf);
    const out = &ow.interface;
    defer out.flush() catch {};

    const path = "ex5-lines.txt";
    const fd: i32 = @intCast(try sys.check(linux.openat(linux.AT.FDCWD, path, .{ .ACCMODE = .RDWR, .CREAT = true, .TRUNC = true }, 0o644)));
    defer _ = linux.unlinkat(linux.AT.FDCWD, path, 0);
    defer _ = linux.close(fd);
    for (0..1000) |i| {
        var line: [32]u8 = undefined;
        try sys.writeAll(fd, try std.fmt.bufPrint(&line, "line number {d}\n", .{i}));
    }
    var st: linux.Statx = undefined;
    _ = try sys.check(linux.statx(fd, "", linux.AT.EMPTY_PATH, .{ .SIZE = true }, &st));
    const size: usize = @intCast(st.size);
    const m = try sys.mmap(size, .{ .READ = true }, .{ .TYPE = .PRIVATE }, fd, 0);
    defer sys.munmap(m);
    var n: usize = 0;
    for (m[0..size]) |c| {
        if (c == '\n') n += 1;
    }
    try out.print("{d} lines in {d} bytes\n", .{ n, size });
}
