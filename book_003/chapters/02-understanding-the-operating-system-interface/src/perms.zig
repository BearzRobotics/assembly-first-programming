// 2.7: permissions. The kernel checks the file's mode bits against the process's user id at every open.
// A file is created with a chosen mode and opened for reading and for writing; the table shows what the kernel allowed.
const std = @import("std");
const linux = std.os.linux;
const sys = @import("sys");
const pr = @import("pr.zig");

fn tryOpen(path: [*:0]const u8, how: linux.O) []const u8 {
    const fd = sys.open(path, how, 0) catch |e| return @errorName(e);
    sys.close(fd);
    return "allowed";
}

pub fn main() !void {
    if (linux.geteuid() == 0) {
        pr.print("running as root: mode bits are not enforced against root, nothing to show\n", .{});
        return;
    }
    const path = "perm-demo.txt";
    pr.print("mode  read     write\n", .{});
    for ([_]linux.mode_t{ 0o000, 0o400, 0o200, 0o600 }) |mode| {
        _ = linux.unlink(path);
        const fd = try sys.open(path, .{ .ACCMODE = .WRONLY, .CREAT = true, .EXCL = true }, 0o600); // always creatable by the owner
        sys.close(fd);
        _ = linux.chmod(path, mode); // now change it
        const r = tryOpen(path, .{ .ACCMODE = .RDONLY });
        const w = tryOpen(path, .{ .ACCMODE = .WRONLY });
        pr.print("{o:0>4}  {s:<8} {s}\n", .{ mode, r, w });
    }
    _ = linux.unlink(path);
}
