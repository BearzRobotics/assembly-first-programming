// 2.8: the environment. The kernel copies it to the new process's stack; a program sees it as a block of NAME=value strings.
//   envdump count           how many variables the standard library sees
//   envdump get NAME...     value of each name, or (unset)
//   envdump raw             the block itself, read back from /proc/self/environ (what the kernel put on the stack)
const std = @import("std");
const sys = @import("sys");
const pr = @import("pr.zig");

pub fn main(init: std.process.Init) !void {
    var it = std.process.Args.Iterator.init(init.minimal.args);
    _ = it.next();
    const mode = it.next() orelse return error.Usage;
    if (std.mem.eql(u8, mode, "count")) {
        pr.print("{d} variables\n", .{init.environ_map.count()});
    } else if (std.mem.eql(u8, mode, "get")) {
        while (it.next()) |name| {
            if (init.environ_map.get(name)) |v| pr.print("{s}={s}\n", .{ name, v }) else pr.print("{s} (unset)\n", .{name});
        }
    } else if (std.mem.eql(u8, mode, "raw")) {
        const fd = try sys.open("/proc/self/environ", .{ .ACCMODE = .RDONLY }, 0);
        defer sys.close(fd);
        var buf: [4096]u8 = undefined;
        const n = try sys.read(fd, &buf);
        var parts = std.mem.splitScalar(u8, buf[0..n], 0);
        while (parts.next()) |entry| if (entry.len > 0) pr.print("[{s}]\n", .{entry});
    } else return error.Usage;
}
