// Exercise 2: memory is not shared between processes, so the child must SEND its result. Here it goes through a pipe.
const std = @import("std");
const linux = std.os.linux;
const sys = @import("sys");
const pr = @import("pr.zig");

pub fn main() !void {
    const p = try sys.pipe(.{});
    const pid = linux.fork();
    if (pid == 0) { // child: compute, send, leave
        sys.close(p[0]);
        const answer: u8 = 6 * 7;
        sys.writeAll(p[1], &[_]u8{answer}) catch {};
        linux.exit_group(0);
    }
    sys.close(p[1]);
    var b: [1]u8 = undefined;
    _ = try sys.read(p[0], &b);
    var status: i32 = 0;
    _ = linux.waitpid(@intCast(pid), &status, 0);
    pr.print("parent received: {d}\n", .{b[0]});
}
