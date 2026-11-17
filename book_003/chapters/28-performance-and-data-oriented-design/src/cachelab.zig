//! Lab 3: the memory hierarchy, measured. Follow a random cycle through a table of indices (every load depends on the
//! previous one, so nothing can be overlapped) and report nanoseconds per load for growing table sizes.
const std = @import("std");
const bench = @import("bench.zig");
const Writer = std.Io.Writer;

/// Fill `next` with a single random cycle over all indices (Sattolo's algorithm), so that chasing visits every slot.
pub fn makeCycle(next: []u32, rng: std.Random) void {
    for (next, 0..) |*v, i| v.* = @intCast(i);
    var i: usize = next.len - 1;
    while (i > 0) : (i -= 1) {
        const j = rng.uintLessThan(usize, i); // j < i: never swap an element with itself, which is what makes it ONE cycle
        std.mem.swap(u32, &next[i], &next[j]);
    }
}

fn chase(next: []const u32, steps: usize) u32 {
    var i: u32 = 0;
    for (0..steps) |_| i = next[i];
    return i;
}

const Job = struct { next: []const u32, steps: usize };

fn chaseJob(j: Job) void {
    std.mem.doNotOptimizeAway(chase(j.next, j.steps));
}

fn seqJob(j: Job) void {
    var s: u32 = 0;
    for (0..j.steps) |k| s +%= j.next[k % j.next.len];
    std.mem.doNotOptimizeAway(s);
}

pub fn run(w: *Writer, alloc: std.mem.Allocator, args: []const []const u8) !void {
    _ = args;
    var prng = std.Random.DefaultPrng.init(12345);
    const steps: usize = 10_000_000;
    const sizes_kib = [_]usize{ 4, 16, 64, 256, 1024, 4096, 16384, 65536, 262144 };
    var first: f64 = 0;
    var last: f64 = 0;
    try w.writeAll("table size   ns per dependent load (min of 5, one run)\n");
    for (sizes_kib) |kib| {
        const n = kib * 1024 / @sizeOf(u32);
        const next = try alloc.alloc(u32, n);
        defer alloc.free(next);
        makeCycle(next, prng.random());
        const st = bench.measure(5, Job{ .next = next, .steps = steps }, chaseJob);
        const per = @as(f64, @floatFromInt(st.min)) / @as(f64, @floatFromInt(steps));
        if (kib == sizes_kib[0]) first = per;
        last = per;
        try w.print("{d:>7} KiB  {d:>7.2}\n", .{ kib, per });
    }
    try w.print("the largest table costs at least 2x more per load than the smallest: {}\n", .{last >= 2 * first});

    // the same table size read in order instead: the prefetcher sees the pattern
    const n = 64 * 1024 * 1024 / @sizeOf(u32);
    const big = try alloc.alloc(u32, n);
    defer alloc.free(big);
    makeCycle(big, prng.random());
    const rnd = bench.measure(5, Job{ .next = big, .steps = steps }, chaseJob);
    const seq = bench.measure(5, Job{ .next = big, .steps = steps }, seqJob);
    try w.print("64 MiB table: dependent random loads {d} ms, sequential reads {d} ms (one run)\n", .{ rnd.min / 1_000_000, seq.min / 1_000_000 });
    try w.print("64 MiB table: random access is at least 3x slower than sequential: {}\n", .{bench.ratio(rnd, seq) >= 3});
}

test "makeCycle makes one cycle through every slot" {
    var prng = std.Random.DefaultPrng.init(1);
    var next: [1000]u32 = undefined;
    makeCycle(&next, prng.random());
    var seen: [1000]bool = @splat(false);
    var i: u32 = 0;
    for (0..1000) |_| {
        try std.testing.expect(!seen[i]);
        seen[i] = true;
        i = next[i];
    }
    try std.testing.expectEqual(@as(u32, 0), i); // back where we started after exactly n steps
}
