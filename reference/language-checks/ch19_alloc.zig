// Chapter 19: Zig passes the allocator as an argument. The same job as bench.asm with three std allocators:
// page_allocator (one mmap per object, like Chapter 14's heap), ArenaAllocator, and MemoryPool (slots with a free list).
const std = @import("std");
const N = 20000;
const Obj = extern struct { v: u32, rest: [52]u8 };                  // 56 bytes
fn nowMs() f64 {
    var ts: std.os.linux.timespec = undefined;
    _ = std.os.linux.clock_gettime(.MONOTONIC, &ts);
    return @as(f64, @floatFromInt(ts.sec)) * 1000.0 + @as(f64, @floatFromInt(ts.nsec)) / 1e6;
}
fn report(what: []const u8, sum: u64, t0: f64) void {
    std.debug.print("Zig {s:<8} checksum {}, {d:.2} ms\n", .{ what, sum, nowMs() - t0 });
}
var refs: [N]*Obj = undefined;
pub fn main() !void {
    const page = std.heap.page_allocator;
    var t0 = nowMs();
    for (0..N) |i| {
        refs[i] = try page.create(Obj);
        refs[i].v = @intCast(i);
    }
    var sum: u64 = 0;
    for (refs) |r| sum += r.v;
    for (refs) |r| page.destroy(r);
    report("page", sum, t0);

    t0 = nowMs();
    var arena = std.heap.ArenaAllocator.init(page);
    const a = arena.allocator();
    for (0..N) |i| {
        refs[i] = try a.create(Obj);
        refs[i].v = @intCast(i);
    }
    sum = 0;
    for (refs) |r| sum += r.v;
    _ = arena.reset(.retain_capacity);                              // everything is released at once; the memory is kept for next time
    arena.deinit();
    report("arena", sum, t0);

    t0 = nowMs();
    const big = try page.alloc(u8, N * @sizeOf(Obj));
    defer page.free(big);
    var fba = std.heap.FixedBufferAllocator.init(big);              // an arena over a buffer you already have
    const f = fba.allocator();
    for (0..N) |i| {
        refs[i] = try f.create(Obj);
        refs[i].v = @intCast(i);
    }
    sum = 0;
    for (refs) |r| sum += r.v;
    fba.reset();
    report("fixedbuf", sum, t0);

    t0 = nowMs();
    const Pool = std.heap.MemoryPool(Obj);
    var pool = try Pool.initCapacity(page, 4);                      // its slots are aligned for the free-list link (8 bytes), so the pointer type says align(8)
    defer pool.deinit(page);
    var prefs: [N]*align(Pool.item_alignment.toByteUnits()) Obj = undefined;
    for (0..N) |i| {
        prefs[i] = try pool.create(page);
        prefs[i].v = @intCast(i);
    }
    sum = 0;
    for (prefs) |r| sum += r.v;
    for (prefs) |r| pool.destroy(r);
    report("pool", sum, t0);
}
