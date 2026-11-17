// Exercise 5: find NAME in the raw environment block (/proc/self/environ), without the standard library's environment map.
//   ex5_envget NAME   prints NAME=value, or "NAME (unset)"
const std = @import("std");
const sys = @import("sys");
const pr = @import("pr.zig");

pub fn main(init: std.process.Init) !void {
    var it = std.process.Args.Iterator.init(init.minimal.args);
    _ = it.next();
    const name = it.next() orelse return error.Usage;
    const fd = try sys.open("/proc/self/environ", .{ .ACCMODE = .RDONLY }, 0);
    defer sys.close(fd);
    var buf: [65536]u8 = undefined;
    var n: usize = 0;
    while (n < buf.len) { // a read may return less than the whole block
        const got = try sys.read(fd, buf[n..]);
        if (got == 0) break;
        n += got;
    }
    var parts = std.mem.splitScalar(u8, buf[0..n], 0);
    while (parts.next()) |entry| {
        if (entry.len > name.len and std.mem.startsWith(u8, entry, name) and entry[name.len] == '=')
            return pr.print("{s}\n", .{entry});
    }
    pr.print("{s} (unset)\n", .{name});
}
