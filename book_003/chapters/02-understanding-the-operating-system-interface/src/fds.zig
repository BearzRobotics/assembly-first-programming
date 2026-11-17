// 2.5: a file descriptor is a small integer, an index into the process's table of open files.
// open returns the LOWEST free number; dup copies an entry; the names live in /proc/self/fd.
const std = @import("std");
const linux = std.os.linux;
const sys = @import("sys");
const pr = @import("pr.zig");

fn target(fd: sys.fd_t, out: *[64]u8) []const u8 {
    var path: [40]u8 = undefined;
    const p = std.fmt.bufPrint(&path, "/proc/self/fd/{d}\x00", .{fd}) catch unreachable; // NUL-terminated by hand
    const n = linux.readlink(@ptrCast(p.ptr), out, out.len);
    return if (linux.errno(n) == .SUCCESS) out[0..n] else "(closed)";
}

pub fn main() !void {
    var t: [64]u8 = undefined;
    const a = try sys.open("/dev/null", .{ .ACCMODE = .RDWR }, 0);
    pr.print("open returned {d}: {s}\n", .{ a, target(a, &t) });
    const b = try sys.dup(a);
    pr.print("dup returned {d}: {s}\n", .{ b, target(b, &t) });
    sys.close(a);
    pr.print("after close({d}): fd {d} is {s}, fd {d} is {s}\n", .{ a, a, target(a, &t), b, target(b, &t) });
    const c = try sys.open("/dev/zero", .{ .ACCMODE = .RDONLY }, 0);
    pr.print("the next open reuses the lowest free number: {d} ({s})\n", .{ c, target(c, &t) });
}
