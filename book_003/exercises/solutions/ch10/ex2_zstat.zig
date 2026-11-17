//! Exercise 2: zstat PATH prints  TYPE MODE NLINK SIZE  (the mode in octal, without the type bits), without following a final link.
const std = @import("std");
const sys = @import("sys");
const linux = std.os.linux;

pub fn main(init: std.process.Init) !void {
    var buf: [512]u8 = undefined;
    var w = std.Io.File.stdout().writer(init.io, &buf);
    const out = &w.interface;
    defer out.flush() catch {};
    const args = try init.minimal.args.toSlice(init.arena.allocator());
    for (args[1..]) |p| {
        const st = try sys.statx(sys.cwd, p, false);
        const kind: []const u8 = switch (st.mode & linux.S.IFMT) {
            linux.S.IFREG => if (st.size == 0) "regular empty file" else "regular file",
            linux.S.IFDIR => "directory",
            linux.S.IFLNK => "symbolic link",
            linux.S.IFCHR => "character special file",
            linux.S.IFBLK => "block special file",
            linux.S.IFIFO => "fifo",
            linux.S.IFSOCK => "socket",
            else => "unknown",
        };
        try out.print("{s} {o} {d} {d}\n", .{ kind, st.mode & 0o7777, st.nlink, st.size });
    }
}
