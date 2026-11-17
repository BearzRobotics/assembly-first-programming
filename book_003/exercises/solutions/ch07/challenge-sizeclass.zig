// Independent challenge: a size-class allocator.  Requests up to 256 bytes with alignment <= 16 come from per-class pools
// (16, 32, 64, 128, 256); everything else comes from a free list.  It must pass the same torture test.
const std = @import("std");
const alloclib = @import("alloclib");
const Pool = alloclib.pool.Pool;
const FreeList = alloclib.freelist.FreeList;
const Alignment = std.mem.Alignment;

const SizeClass = struct {
    pools: [5]Pool,
    big: *FreeList,
    pool_allocs: usize = 0,
    big_allocs: usize = 0,

    const classes = [5]usize{ 16, 32, 64, 128, 256 };

    fn init(backing: std.mem.Allocator, big: *FreeList) SizeClass {
        var s: SizeClass = .{ .pools = undefined, .big = big };
        for (&s.pools, classes) |*p, c| p.* = Pool.init(backing, c, .fromByteUnits(16), 64);
        return s;
    }

    fn deinit(self: *SizeClass) void {
        for (&self.pools) |*p| p.deinit();
    }

    /// Which pool serves this request, or null for the free list.  alloc, resize and free must all use the same rule.
    fn class_of(len: usize, alignment: Alignment) ?usize {
        if (len > 256 or alignment.toByteUnits() > 16) return null;
        for (classes, 0..) |c, i| if (len <= c) return i;
        return null;
    }

    fn allocator(self: *SizeClass) std.mem.Allocator {
        return .{ .ptr = self, .vtable = &.{ .alloc = alloc, .resize = resize, .remap = std.mem.Allocator.noRemap, .free = free } };
    }

    fn alloc(ctx: *anyopaque, len: usize, alignment: Alignment, ra: usize) ?[*]u8 {
        const self: *SizeClass = @ptrCast(@alignCast(ctx));
        if (class_of(len, alignment)) |c| {
            self.pool_allocs += 1;
            const slot = self.pools[c].create() catch return null;
            return slot.ptr;
        }
        self.big_allocs += 1;
        return self.big.allocator().rawAlloc(len, alignment, ra);
    }

    fn resize(ctx: *anyopaque, memory: []u8, alignment: Alignment, new_len: usize, ra: usize) bool {
        const self: *SizeClass = @ptrCast(@alignCast(ctx));
        const old = class_of(memory.len, alignment);
        const new = class_of(new_len, alignment);
        if (old != new) return false; // moving between sources would make free() pick the wrong one
        if (old != null) return true; // same class: the slot is big enough
        return self.big.allocator().rawResize(memory, alignment, new_len, ra);
    }

    fn free(ctx: *anyopaque, memory: []u8, alignment: Alignment, ra: usize) void {
        const self: *SizeClass = @ptrCast(@alignCast(ctx));
        if (class_of(memory.len, alignment)) |c| {
            self.pools[c].destroy(memory.ptr[0..self.pools[c].slot_size]);
        } else self.big.allocator().rawFree(memory, alignment, ra);
    }
};

pub fn main(init: std.process.Init) !void {
    var buf: [1024]u8 = undefined;
    var fw = std.Io.File.stdout().writer(init.io, &buf);
    const w = &fw.interface;
    defer w.flush() catch {};
    var storage: [1 << 18]u8 align(16) = undefined;
    var fl = FreeList.init(&storage, .best_fit);
    var sc = SizeClass.init(std.heap.page_allocator, &fl);
    defer sc.deinit();
    const r = try alloclib.torture.run(sc.allocator(), .{ .seed = 9, .steps = 20000, .max_len = 600 });
    try w.print("size classes: torture ok ({d} allocs, {d} frees)\n", .{ r.allocs, r.frees });
    try w.print("served by pools: {d}, by the free list: {d}\n", .{ sc.pool_allocs, sc.big_allocs });
    var live: usize = 0;
    for (sc.pools) |p| live += p.live;
    try w.print("pool slots still live: {d}\n", .{live});
    try fl.check();
}
