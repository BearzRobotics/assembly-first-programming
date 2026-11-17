//! Documentation exercise: man 2 clock_gettime. Which clock measures an interval, and what resolution does it have?
const std = @import("std");
const linux = std.os.linux;

pub fn main(init: std.process.Init) !void {
    var buf: [2048]u8 = undefined;
    var ow = std.Io.File.stdout().writer(init.io, &buf);
    const w = &ow.interface;
    inline for (.{ .{ "CLOCK_MONOTONIC", linux.CLOCK.MONOTONIC }, .{ "CLOCK_MONOTONIC_RAW", linux.CLOCK.MONOTONIC_RAW }, .{ "CLOCK_REALTIME", linux.CLOCK.REALTIME }, .{ "CLOCK_PROCESS_CPUTIME_ID", linux.CLOCK.PROCESS_CPUTIME_ID } }) |c| {
        var res: linux.timespec = undefined;
        const rc = linux.clock_getres(c[1], &res);
        if (linux.errno(rc) == .SUCCESS) {
            try w.print("{s}: resolution {d} ns\n", .{ c[0], res.sec * 1_000_000_000 + res.nsec });
        } else try w.print("{s}: error\n", .{c[0]});
    }
    var prev: linux.timespec = undefined;
    _ = linux.clock_gettime(.MONOTONIC, &prev);
    var ok = true;
    for (0..1_000_000) |_| {
        var t: linux.timespec = undefined;
        _ = linux.clock_gettime(.MONOTONIC, &t);
        if (t.sec < prev.sec or (t.sec == prev.sec and t.nsec < prev.nsec)) ok = false;
        prev = t;
    }
    try w.print("CLOCK_MONOTONIC never went backwards in 1,000,000 reads: {}\n", .{ok});
    try w.flush();
}
