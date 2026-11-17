//! A small benchmark harness: run a function several times, report minimum, median and maximum wall time.
//! The minimum is the number to compare (noise only ever adds time); the spread tells you how far to trust it.
const std = @import("std");
const linux = std.os.linux;

pub fn nowNs() u64 {
    var ts: linux.timespec = undefined;
    _ = linux.clock_gettime(.MONOTONIC, &ts);
    return @as(u64, @intCast(ts.sec)) * 1_000_000_000 + @as(u64, @intCast(ts.nsec));
}

pub const Stats = struct {
    min: u64,
    median: u64,
    max: u64,
    reps: usize,

    /// Spread of the run: how much slower the slowest repetition was than the fastest, as a ratio.
    pub fn spread(self: Stats) f64 {
        return @as(f64, @floatFromInt(self.max)) / @as(f64, @floatFromInt(@max(self.min, 1)));
    }
};

pub const max_reps = 64;

/// Call `f(ctx)` once to warm up (page faults, caches, lazy binding), then `reps` times with a clock read around each.
pub fn measure(reps: usize, ctx: anytype, comptime f: anytype) Stats {
    std.debug.assert(reps >= 1 and reps <= max_reps);
    f(ctx);
    var t: [max_reps]u64 = undefined;
    for (0..reps) |i| {
        const t0 = nowNs();
        f(ctx);
        t[i] = nowNs() - t0;
    }
    return summarize(t[0..reps]);
}

pub fn summarize(times: []u64) Stats {
    std.mem.sort(u64, times, {}, std.sort.asc(u64));
    return .{ .min = times[0], .median = times[times.len / 2], .max = times[times.len - 1], .reps = times.len };
}

/// Ratio of two minimums: how many times faster `b` is than `a` (greater than 1 means b is faster).
pub fn ratio(a: Stats, b: Stats) f64 {
    return @as(f64, @floatFromInt(a.min)) / @as(f64, @floatFromInt(@max(b.min, 1)));
}

test "summarize orders the samples" {
    var t = [_]u64{ 5, 1, 9, 3, 7 };
    const s = summarize(&t);
    try std.testing.expectEqual(@as(u64, 1), s.min);
    try std.testing.expectEqual(@as(u64, 5), s.median);
    try std.testing.expectEqual(@as(u64, 9), s.max);
    try std.testing.expectApproxEqAbs(@as(f64, 9.0), s.spread(), 1e-9);
}

test "the clock never goes backwards over a million reads" {
    var prev = nowNs();
    for (0..1_000_000) |_| {
        const t = nowNs();
        try std.testing.expect(t >= prev);
        prev = t;
    }
}
