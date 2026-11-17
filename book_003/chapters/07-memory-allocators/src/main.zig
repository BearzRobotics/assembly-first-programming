//! alloctool: look inside the chapter's allocators.
//!   alloctool layout                 a scripted sequence on a 1 KiB free list, with a dump after every step
//!   alloctool frag first|best        fragmentation after a fixed random workload
//!   alloctool torture POLICY [BUG]   the torture test, optionally against a deliberately broken allocator
//!   alloctool bench                  nanoseconds per allocate/free pair for each allocator (machine dependent)
const std = @import("std");
const lib = @import("lib.zig");
const FreeList = lib.freelist.FreeList;

pub fn main(init: std.process.Init) !void {
    const io = init.io;
    var buf: [4096]u8 = undefined;
    var fw = std.Io.File.stdout().writer(io, &buf);
    const w = &fw.interface;
    defer w.flush() catch {};
    const args = try init.minimal.args.toSlice(init.arena.allocator());
    if (args.len < 2) return usage(w);
    const cmd = args[1];
    if (std.mem.eql(u8, cmd, "layout")) return layout(w);
    if (std.mem.eql(u8, cmd, "frag") and args.len == 3) return frag(w, parse_policy(args[2]) orelse return usage(w));
    if (std.mem.eql(u8, cmd, "torture") and args.len >= 3) {
        const bug: lib.freelist.Bug = if (args.len >= 4) std.meta.stringToEnum(lib.freelist.Bug, args[3]) orelse return usage(w) else .none;
        const hook = !(args.len >= 5 and std.mem.eql(u8, args[4], "nohook"));
        return torture(w, parse_policy(args[2]) orelse return usage(w), bug, hook);
    }
    if (std.mem.eql(u8, cmd, "bench")) return bench(w, io);
    return usage(w);
}

fn usage(w: *std.Io.Writer) !void {
    try w.writeAll("usage: alloctool layout | frag first|best | torture first|best [none|overlap|no_coalesce|stale_prev [nohook]] | bench\n");
}

fn parse_policy(s: []const u8) ?lib.freelist.Policy {
    if (std.mem.eql(u8, s, "first")) return .first_fit;
    if (std.mem.eql(u8, s, "best")) return .best_fit;
    return null;
}

fn layout(w: *std.Io.Writer) !void {
    var storage: [1024]u8 align(256) = undefined;
    var fl = FreeList.init(&storage, .first_fit);
    const a = fl.allocator();
    try w.writeAll("start\n");
    try fl.dump(w);
    const p1 = try a.alloc(u8, 100);
    const p2 = try a.alloc(u8, 200);
    const p3 = try a.alloc(u8, 50);
    const p4 = try a.alloc(u8, 300);
    try w.writeAll("after alloc 100, 200, 50, 300\n");
    try fl.dump(w);
    a.free(p2);
    try w.writeAll("after free of the 200\n");
    try fl.dump(w);
    a.free(p3);
    try w.writeAll("after free of the 50 (its neighbour on the left is free: they merge)\n");
    try fl.dump(w);
    const p5 = try a.alignedAlloc(u8, .fromByteUnits(64), 10);
    try w.print("alloc 10 bytes aligned to 64: payload at +{d} (a multiple of 64: {})\n", .{ @intFromPtr(p5.ptr) - @intFromPtr(&storage), @intFromPtr(p5.ptr) % 64 == 0 });
    try fl.dump(w);
    a.free(p1);
    a.free(p4);
    a.free(p5);
    try w.writeAll("after freeing everything\n");
    try fl.dump(w);
    try fl.check();
}

fn print_stats(w: *std.Io.Writer, label: []const u8, fl: *FreeList) !void {
    const s = fl.stats();
    try w.print("{s}: used {d} blocks / {d} bytes; free {d} blocks / {d} bytes; largest free block {d}\n", .{ label, s.used_blocks, s.used_bytes, s.free_blocks, s.free_bytes, s.largest_free });
}

/// A fixed random workload on a 64 KiB buffer: grow to about half full, then churn (free a random block, allocate a random one)
/// and count the allocations that failed although half the memory was free.  At the end ask for 512-byte blocks.
fn frag(w: *std.Io.Writer, policy: lib.freelist.Policy) !void {
    var storage: [65536]u8 align(256) = undefined;
    var fl = FreeList.init(&storage, policy);
    const a = fl.allocator();
    var prng = std.Random.DefaultPrng.init(42);
    const rnd = prng.random();
    var live: [1024][]u8 = undefined;
    var n: usize = 0;
    var failed: usize = 0;
    var live_bytes: usize = 0;
    const target = storage.len / 2;
    for (0..50_000) |_| {
        if (live_bytes < target) {
            const len = 16 + rnd.uintLessThan(usize, 496);
            if (a.alloc(u8, len)) |p| {
                live[n] = p;
                n += 1;
                live_bytes += len;
            } else |_| failed += 1;
        } else {
            const i = rnd.uintLessThan(usize, n);
            live_bytes -= live[i].len;
            a.free(live[i]);
            n -= 1;
            live[i] = live[n];
        }
    }
    try w.print("policy {s}\n", .{@tagName(policy)});
    try w.print("live blocks {d}, live payload {d} bytes, allocations refused during the churn {d}\n", .{ n, live_bytes, failed });
    try print_stats(w, "state", &fl);
    try w.writeAll("map, one cell per KiB (# mostly used, . mostly free):\n");
    try fl.map(w, 1024);
    var big: usize = 0;
    var bigs: [256][]u8 = undefined;
    while (big < bigs.len) : (big += 1) bigs[big] = a.alloc(u8, 512) catch break;
    try w.print("512-byte blocks that still fit: {d}\n", .{big});
    try fl.check();
}

fn torture(w: *std.Io.Writer, policy: lib.freelist.Policy, bug: lib.freelist.Bug, hook: bool) !void {
    var storage: [16384]u8 align(256) = undefined; // alignment fixed so that the counts below do not depend on where the stack is
    var fl = FreeList.init(&storage, policy);
    fl.bug = bug;
    const hook_fn = struct {
        fn f(ctx: *anyopaque) anyerror!void {
            const p: *FreeList = @ptrCast(@alignCast(ctx));
            try p.check();
        }
    }.f;
    const r = lib.torture.run(fl.allocator(), .{ .seed = 1, .hook_ctx = &fl, .hook = if (hook) hook_fn else null }) catch |e| {
        try w.print("torture {s} {s}: REJECTED ({s})\n", .{ @tagName(policy), @tagName(bug), @errorName(e) });
        try w.flush();
        std.process.exit(1);
    };
    try w.print("torture {s} {s}: ok ({d} allocs, {d} frees, {d} resizes of which {d} in place)\n", .{ @tagName(policy), @tagName(bug), r.allocs, r.frees, r.resizes, r.resizes_in_place });
}

const batches = 2000;
const batch = 128;

/// Allocate `batch` blocks of `size` bytes, then free them in a scrambled order (stride 37 over 128 slots visits every slot once),
/// `batches` times.  Reports nanoseconds per allocation+free pair.  The scrambled order makes the free list and the pool
/// do real work; a loop that frees the block it just allocated would only measure the best case.
fn time_batches(io: std.Io, a: std.mem.Allocator, size: usize) !u64 {
    var ptrs: [batch][]u8 = undefined;
    const t0 = std.Io.Clock.awake.now(io).nanoseconds;
    for (0..batches) |_| {
        for (&ptrs) |*p| {
            p.* = try a.alloc(u8, size);
            p.*[0] = 1;
        }
        std.mem.doNotOptimizeAway(&ptrs);
        for (0..batch) |i| a.free(ptrs[(i * 37) % batch]);
    }
    const t1 = std.Io.Clock.awake.now(io).nanoseconds;
    return @intCast(@divTrunc(t1 - t0, batches * batch));
}

fn bench(w: *std.Io.Writer, io: std.Io) !void {
    var storage: [1 << 20]u8 align(16) = undefined;
    var fl = FreeList.init(&storage, .first_fit);
    try w.print("nanoseconds per alloc+free pair, 64-byte blocks, {d} batches of {d} (one run; machine dependent)\n", .{ batches, batch });
    try w.print("  freelist (first fit)   {d:>6}\n", .{try time_batches(io, fl.allocator(), 64)});
    try w.print("  std smp_allocator      {d:>6}\n", .{try time_batches(io, std.heap.smp_allocator, 64)});
    try w.print("  std page_allocator     {d:>6}   (one mmap and one munmap per block)\n", .{try time_batches(io, std.heap.page_allocator, 64)});
    var arena = lib.arena.Arena.init(std.heap.page_allocator, 1 << 20);
    defer arena.deinit();
    var t0 = std.Io.Clock.awake.now(io).nanoseconds;
    for (0..batches) |_| {
        for (0..batch) |_| std.mem.doNotOptimizeAway((try arena.allocator().alloc(u8, 64)).ptr);
        arena.reset(); // an arena frees everything at once
    }
    var t1 = std.Io.Clock.awake.now(io).nanoseconds;
    try w.print("  arena (reset/batch)    {d:>6}\n", .{@as(u64, @intCast(@divTrunc(t1 - t0, batches * batch)))});
    var pool = lib.pool.Pool.init(std.heap.page_allocator, 64, .fromByteUnits(16), 1024);
    defer pool.deinit();
    var slots: [batch][]u8 = undefined;
    t0 = std.Io.Clock.awake.now(io).nanoseconds;
    for (0..batches) |_| {
        for (&slots) |*s| s.* = try pool.create();
        std.mem.doNotOptimizeAway(&slots);
        for (0..batch) |i| pool.destroy(slots[(i * 37) % batch]);
    }
    t1 = std.Io.Clock.awake.now(io).nanoseconds;
    try w.print("  pool (64-byte slots)   {d:>6}\n", .{@as(u64, @intCast(@divTrunc(t1 - t0, batches * batch)))});
}
