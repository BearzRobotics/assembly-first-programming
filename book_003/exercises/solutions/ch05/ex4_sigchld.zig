//! Exercise 4: three children exit at about the same time. SIGCHLD does not queue, so the handler must reap in a loop.
const std = @import("std");
const linux = std.os.linux;

var reaped: std.atomic.Value(u32) = .init(0);
var signals: std.atomic.Value(u32) = .init(0);

fn onChld(_: linux.SIG) callconv(.c) void {
    _ = signals.fetchAdd(1, .monotonic);
    while (true) {
        var st: i32 = 0;
        const r = linux.wait4(-1, &st, linux.W.NOHANG, null); // -1: any child; WNOHANG: do not block
        if (@as(isize, @bitCast(r)) <= 0) break; // 0: children exist but none has exited; negative: no children
        _ = reaped.fetchAdd(1, .monotonic);
    }
}

pub fn main(init: std.process.Init) !void {
    var obuf: [1024]u8 = undefined;
    var ow = std.Io.File.stdout().writer(init.io, &obuf);
    const out = &ow.interface;
    defer out.flush() catch {};

    const act: linux.Sigaction = .{ .handler = .{ .handler = onChld }, .mask = linux.sigemptyset(), .flags = linux.SA.RESTART };
    _ = linux.sigaction(.CHLD, &act, null);
    for (0..3) |_| {
        if (linux.fork() == 0) linux.exit_group(0);
    }
    var tries: usize = 0;
    while (reaped.load(.monotonic) < 3 and tries < 2000) : (tries += 1) {
        const ts = linux.timespec{ .sec = 0, .nsec = 2_000_000 };
        _ = linux.nanosleep(&ts, null);
    }
    try out.print("reaped {d} children; handler invocations <= 3: {}\n", .{ reaped.load(.monotonic), signals.load(.monotonic) <= 3 });
}
