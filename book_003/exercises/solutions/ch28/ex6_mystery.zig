//! Exercise 6: which of the three stages is the bottleneck? The program samples itself (as perflab hot does) and
//! prints the interrupted instruction addresses; the exercise is to find the dominant function from them.
const std = @import("std");
const linux = std.os.linux;

const UContext = extern struct { flags: u64, link: ?*anyopaque, stack: linux.stack_t, gregs: [23]u64 };
var samples: [1 << 16]u64 = undefined;
var n_samples: usize = 0;

fn onProf(_: linux.SIG, _: *const linux.siginfo_t, ctx: ?*anyopaque) callconv(.c) void {
    const uc: *const UContext = @ptrCast(@alignCast(ctx.?));
    if (n_samples < samples.len) {
        samples[n_samples] = uc.gregs[16];
        n_samples += 1;
    }
}
const Itimerval = extern struct { interval_sec: i64, interval_usec: i64, value_sec: i64, value_usec: i64 };

fn spin(n: u64, seed: u64) u64 {
    var x: u64 = seed;
    for (0..n) |_| {
        x ^= x << 13;
        x ^= x >> 7;
        x ^= x << 17;
    }
    return x;
}
noinline fn parse(n: u64) u64 {
    return spin(n * 3, 1);
}
noinline fn transform(n: u64) u64 {
    return spin(n * 14, 2);
}
noinline fn emit(n: u64) u64 {
    return spin(n * 3, 3);
}

pub fn main(init: std.process.Init) !void {
    var buf: [1 << 16]u8 = undefined;
    var ow = std.Io.File.stdout().writer(init.io, &buf);
    const w = &ow.interface;
    const act: linux.Sigaction = .{ .handler = .{ .sigaction = onProf }, .mask = linux.sigemptyset(), .flags = linux.SA.SIGINFO | linux.SA.RESTART };
    _ = linux.sigaction(.PROF, &act, null);
    const tv: Itimerval = .{ .interval_sec = 0, .interval_usec = 1000, .value_sec = 0, .value_usec = 1000 };
    _ = linux.syscall3(.setitimer, 2, @intFromPtr(&tv), 0);
    var sink: u64 = 0;
    for (0..5) |_| {
        sink ^= parse(10_000_000);
        sink ^= transform(10_000_000);
        sink ^= emit(10_000_000);
    }
    const off: Itimerval = .{ .interval_sec = 0, .interval_usec = 0, .value_sec = 0, .value_usec = 0 };
    _ = linux.syscall3(.setitimer, 2, @intFromPtr(&off), 0);
    std.mem.doNotOptimizeAway(sink);
    for (samples[0..n_samples]) |a| try w.print("{x}\n", .{a});
    try w.flush();
}
