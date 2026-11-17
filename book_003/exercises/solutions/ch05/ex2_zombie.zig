//! Exercise 2: make a zombie, look at it, reap it.
const std = @import("std");
const linux = std.os.linux;

pub fn main(init: std.process.Init) !void {
    var obuf: [1024]u8 = undefined;
    var ow = std.Io.File.stdout().writer(init.io, &obuf);
    const out = &ow.interface;
    defer out.flush() catch {};

    const pid: i32 = @intCast(linux.fork());
    if (pid == 0) linux.exit_group(0); // the child exits at once; nobody has waited for it

    var path: [64:0]u8 = undefined;
    const p = try std.fmt.bufPrintSentinel(&path, "/proc/{d}/stat", .{pid}, 0);
    var state: u8 = '?';
    for (0..1000) |_| {
        var buf: [512]u8 = undefined;
        const fd: i32 = @intCast(linux.openat(linux.AT.FDCWD, p.ptr, .{ .ACCMODE = .RDONLY }, 0));
        const n = linux.read(fd, &buf, buf.len);
        _ = linux.close(fd);
        const close = std.mem.lastIndexOfScalar(u8, buf[0..n], ')').?;
        state = buf[close + 2]; // "pid (name) S ..." : the state is two bytes after the last ")"
        if (state == 'Z') break;
        const ts = linux.timespec{ .sec = 0, .nsec = 2_000_000 };
        _ = linux.nanosleep(&ts, null);
    }
    try out.print("child state before wait: {c}\n", .{state});

    var status: i32 = 0;
    _ = linux.wait4(pid, &status, 0, null);
    const gone = linux.errno(linux.openat(linux.AT.FDCWD, p.ptr, .{ .ACCMODE = .RDONLY }, 0));
    try out.print("after wait4, /proc/{{pid}}/stat: {s}\n", .{@tagName(gone)});
}
