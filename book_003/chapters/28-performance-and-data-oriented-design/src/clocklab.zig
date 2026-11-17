//! Lab 1: measuring honestly. What the clock can do, what a benchmark in the wrong build mode measures,
//! and the loop the compiler removed.
const std = @import("std");
const linux = std.os.linux;
const bench = @import("bench.zig");
const Writer = std.Io.Writer;

fn xorshiftLoop(n: u64) u64 {
    var x: u64 = 88172645463325252;
    var sum: u64 = 0;
    for (0..n) |_| {
        x ^= x << 13;
        x ^= x >> 7;
        x ^= x << 17;
        sum +%= x;
    }
    return sum;
}

const Work = struct { n: u64 };

fn discard(w: Work) void {
    _ = xorshiftLoop(w.n); // the result is not used: an optimising compiler may delete the whole loop
}

fn keep(w: Work) void {
    std.mem.doNotOptimizeAway(xorshiftLoop(w.n));
}

const SortJob = struct { src: []const u32, dst: []u32 };

fn sortJob(j: SortJob) void {
    @memcpy(j.dst, j.src);
    std.mem.sort(u32, j.dst, {}, std.sort.asc(u32));
    std.mem.doNotOptimizeAway(j.dst.ptr);
}

pub fn run(w: *Writer, alloc: std.mem.Allocator, args: []const []const u8) !void {
    _ = args;
    var res: linux.timespec = undefined;
    _ = linux.clock_getres(.MONOTONIC, &res);
    try w.print("CLOCK_MONOTONIC resolution: {d} s {d} ns\n", .{ res.sec, res.nsec });

    // the cost of the measurement itself: two clock reads back to back
    var empty: [bench.max_reps]u64 = undefined;
    for (&empty) |*e| {
        const t0 = bench.nowNs();
        e.* = bench.nowNs() - t0;
    }
    const e = bench.summarize(&empty);
    try w.print("an empty measurement (two clock reads) takes {d} ns at best (one run)\n", .{e.min});
    try w.print("... so a measurement under one microsecond is mostly the clock: {}\n", .{e.min < 1000});

    const work: Work = .{ .n = 20_000_000 };
    const used = bench.measure(5, work, keep);
    const unused = bench.measure(5, work, discard);
    try w.print("xorshift x 20M, result kept:      min {d} ms, median {d} ms, max {d} ms (one run)\n", .{ used.min / 1_000_000, used.median / 1_000_000, used.max / 1_000_000 });
    try w.print("xorshift x 20M, result discarded: min {d} ns (one run)\n", .{unused.min});
    try w.print("the discarded loop was at least 50x faster, i.e. the compiler removed it: {}\n", .{bench.ratio(used, unused) >= 50});
    // a call-heavy workload: sorting calls the comparison function millions of times
    const src = try alloc.alloc(u32, 200_000);
    defer alloc.free(src);
    const dst = try alloc.alloc(u32, 200_000);
    defer alloc.free(dst);
    var prng = std.Random.DefaultPrng.init(1);
    for (src) |*v| v.* = prng.random().int(u32);
    const sorted = bench.measure(5, SortJob{ .src = src, .dst = dst }, sortJob);
    try w.print("sort of 200000 u32 ({s} build): min {d} us (one run)\n", .{ @tagName(@import("builtin").mode), sorted.min / 1000 });
    try w.print("spread of the kept runs (max/min) is below 3 on a quiet machine; this run: {d:.2}\n", .{used.spread()});
}
