// Exercise 4: to open a file you need permission on EVERY directory on the path: execute (search) permission on each directory.
const std = @import("std");
const linux = std.os.linux;
const sys = @import("sys");
const pr = @import("pr.zig");

pub fn main() !void {
    if (linux.geteuid() == 0) return pr.print("running as root: nothing to show\n", .{});
    _ = linux.mkdir("perm-dir", 0o700);
    const f = try sys.open("perm-dir/file.txt", .{ .ACCMODE = .WRONLY, .CREAT = true, .TRUNC = true }, 0o600);
    sys.close(f);
    pr.print("dir   open perm-dir/file.txt\n", .{});
    for ([_]linux.mode_t{ 0o700, 0o600, 0o400, 0o100, 0o000 }) |mode| {
        _ = linux.chmod("perm-dir", mode);
        const r: []const u8 = if (sys.open("perm-dir/file.txt", .{ .ACCMODE = .RDONLY }, 0)) |fd| blk: {
            sys.close(fd);
            break :blk "allowed";
        } else |e| @errorName(e);
        pr.print("{o:0>4}  {s}\n", .{ mode, r });
    }
    _ = linux.chmod("perm-dir", 0o700);
    _ = linux.unlink("perm-dir/file.txt");
    _ = linux.rmdir("perm-dir");
}
