//! Lab 6: a profiler you can read in one screen. `perflab hot` runs a workload with a known split of the work
//! (90 : 9 : 1 iterations of the same loop in three functions) while a SIGPROF timer interrupts it every millisecond
//! of CPU time; the handler records the interrupted instruction address. `sampleprof.py` turns addresses into names.
//! x86-64 Linux only: the saved registers are read from the signal's ucontext at a fixed offset (section 28.7).
const std = @import("std");
const linux = std.os.linux;
const Writer = std.Io.Writer;

const max_samples = 1 << 16;
var samples: [max_samples]u64 = undefined;
var n_samples: usize = 0;

/// The leading part of x86-64's `struct ucontext` (glibc `ucontext_t`): flags, link, stack, then `gregs[23]`;
/// REG_RIP is general register number 16 (`man 2 sigaction`, `<sys/ucontext.h>`).
const UContext = extern struct {
    flags: u64,
    link: ?*anyopaque,
    stack: linux.stack_t,
    gregs: [23]u64,
};
const REG_RIP = 16;

fn onProf(_: linux.SIG, _: *const linux.siginfo_t, ctx: ?*anyopaque) callconv(.c) void {
    const uc: *const UContext = @ptrCast(@alignCast(ctx.?));
    if (n_samples < max_samples) {
        samples[n_samples] = uc.gregs[REG_RIP];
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

noinline fn heavy(n: u64) u64 {
    return spin(n * 90, 1);
}
noinline fn medium(n: u64) u64 {
    return spin(n * 9, 2);
}
noinline fn light(n: u64) u64 {
    return spin(n, 3);
}

pub fn run(w: *Writer, args: []const []const u8) !void {
    const act: linux.Sigaction = .{ .handler = .{ .sigaction = onProf }, .mask = linux.sigemptyset(), .flags = linux.SA.SIGINFO | linux.SA.RESTART };
    _ = linux.sigaction(.PROF, &act, null);
    const tv: Itimerval = .{ .interval_sec = 0, .interval_usec = 1000, .value_sec = 0, .value_usec = 1000 };
    _ = linux.syscall3(.setitimer, 2, @intFromPtr(&tv), 0); // ITIMER_PROF = 2: counts CPU time of this process
    var sink: u64 = 0;
    _ = args;
    const scale: u64 = 4_000_000;
    for (0..5) |_| {
        sink ^= heavy(scale);
        sink ^= medium(scale);
        sink ^= light(scale);
    }
    const off: Itimerval = .{ .interval_sec = 0, .interval_usec = 0, .value_sec = 0, .value_usec = 0 };
    _ = linux.syscall3(.setitimer, 2, @intFromPtr(&off), 0);
    std.mem.doNotOptimizeAway(sink);
    for (samples[0..n_samples]) |a| try w.print("{x}\n", .{a});
}
