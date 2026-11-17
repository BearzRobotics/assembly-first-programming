//! Exercise 5: a zombie is a child that has exited and has not been waited for. Look at its state in /proc, then reap it.
const std = @import("std");
const sys = @import("sys");
const linux = sys.linux;

fn stateOf(pid: i32) u8 {
    var path: [40:0]u8 = undefined;
    _ = std.fmt.bufPrintSentinel(&path, "/proc/{d}/stat", .{pid}, 0) catch return '?';
    const rc = linux.open(&path, .{ .CLOEXEC = true }, 0);
    if (linux.errno(rc) != .SUCCESS) return '-'; // no such process
    const fd: i32 = @intCast(rc);
    defer sys.close(fd);
    var buf: [256]u8 = undefined;
    const n = sys.read(fd, &buf) catch return '?';
    const close = std.mem.lastIndexOfScalar(u8, buf[0..n], ')') orelse return '?';
    return buf[close + 2]; // "pid (comm) S ...": the state letter follows ") "
}

pub fn main() !void {
    const pid = try sys.fork();
    if (pid == 0) sys.exit(5); // the child exits at once
    sys.sleepMs(200);
    sys.print("child state before wait4: {c} (Z = zombie)\n", .{stateOf(pid)});
    _ = try sys.waitFor(pid);
    const after = stateOf(pid);
    sys.print("child state after wait4: {s}\n", .{if (after == '-') "gone" else "still there"});
}
