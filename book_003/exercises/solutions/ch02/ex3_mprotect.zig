// Exercise 3: the same page, three protections. mprotect changes what the hardware allows without moving the data.
const std = @import("std");
const linux = std.os.linux;
const sys = @import("sys");
const pr = @import("pr.zig");
pub const std_options: std.Options = .{ .enable_segfault_handler = false };

fn tryWrite(m: []align(4096) u8, label: []const u8) void {
    const pid = linux.fork();
    if (pid == 0) {
        const p: *volatile u8 = &m[0];
        p.* += 1;
        linux.exit_group(0);
    }
    var status: i32 = 0;
    _ = linux.waitpid(@intCast(pid), &status, 0);
    const st: u32 = @bitCast(status);
    pr.print("{s}: {s}\n", .{ label, if (linux.W.IFSIGNALED(st)) "write killed the child (SEGV)" else "write allowed" });
}

pub fn main() !void {
    const m = try sys.mapAnon(4096, .{ .READ = true, .WRITE = true });
    m[0] = 7;
    tryWrite(m, "read-write");
    try sys.protect(m, .{ .READ = true });
    tryWrite(m, "read-only ");
    pr.print("the parent can still read it: {d}\n", .{m[0]});
    try sys.protect(m, .{ .READ = true, .WRITE = true });
    tryWrite(m, "read-write again");
}
