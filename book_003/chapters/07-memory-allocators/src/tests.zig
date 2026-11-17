const std = @import("std");
const lib = @import("lib.zig");
const FreeList = lib.freelist.FreeList;
const torture = lib.torture;

fn check_hook(ctx: *anyopaque) anyerror!void {
    const fl: *FreeList = @ptrCast(@alignCast(ctx));
    try fl.check();
}

fn torture_freelist(policy: lib.freelist.Policy, bug: lib.freelist.Bug, seed: u64) !torture.Result {
    var storage: [16384]u8 align(16) = undefined;
    var fl = FreeList.init(&storage, policy);
    fl.bug = bug;
    const r = try torture.run(fl.allocator(), .{ .seed = seed, .hook_ctx = &fl, .hook = check_hook });
    try fl.check();
    const s = fl.stats();
    if (s.free_blocks != 1 or s.largest_free != storage.len) return error.NotOneFreeBlock; // everything freed: one block again
    return r;
}

test "freelist survives the torture test (both policies, three seeds)" {
    for ([_]lib.freelist.Policy{ .first_fit, .best_fit }) |p| {
        for ([_]u64{ 1, 2, 3 }) |seed| {
            const r = try torture_freelist(p, .none, seed);
            try std.testing.expect(r.allocs > 5000 and r.frees > 3000);
        }
    }
}

// The controls: a test that cannot fail proves nothing.  Each deliberate fault must be rejected.
test "control: the overlap fault is caught" {
    // the invariant check sees a block header that a neighbour's payload has overwritten
    try std.testing.expectError(error.BadBlockSize, torture_freelist(.first_fit, .overlap, 1));
}
test "control: the no-coalesce fault is caught" {
    try std.testing.expectError(error.UncoalescedNeighbours, torture_freelist(.first_fit, .no_coalesce, 1));
}
test "control: the stale-tag fault is caught" {
    try std.testing.expectError(error.BadPrevSize, torture_freelist(.first_fit, .stale_prev, 1));
}

test "arena survives the torture test" {
    var arena = lib.arena.Arena.init(std.heap.page_allocator, 64 * 1024);
    defer arena.deinit();
    _ = try torture.run(arena.allocator(), .{ .seed = 7, .steps = 5000 });
}

fn worker(a: std.mem.Allocator, seed: u64, failed: *std.atomic.Value(u32)) void {
    if (torture.run(a, .{ .seed = seed, .steps = 4000, .live_max = 16 })) |_| {} else |_| {
        _ = failed.fetchAdd(1, .monotonic);
    }
}

test "four threads share one locked free list" {
    var storage: [1 << 20]u8 align(16) = undefined;
    var fl = FreeList.init(&storage, .first_fit);
    var locked = lib.locked.Locked.init(fl.allocator());
    var failed: std.atomic.Value(u32) = .init(0);
    var threads: [4]std.Thread = undefined;
    for (&threads, 0..) |*t, i| t.* = try std.Thread.spawn(.{}, worker, .{ locked.allocator(), @as(u64, 100 + i), &failed });
    for (threads) |t| t.join();
    try std.testing.expectEqual(@as(u32, 0), failed.load(.monotonic));
    try fl.check();
    try std.testing.expectEqual(@as(usize, 1), fl.stats().free_blocks);
}
