// Exercise 4: make the pool refuse a double free and a pointer that is not one of its slots.
const std = @import("std");
const alloclib = @import("alloclib");
const Pool = alloclib.pool.Pool;

const CheckedPool = struct {
    pool: Pool,

    fn on_free_list(self: *CheckedPool, slot: []u8) bool {
        var it = self.pool.free_list;
        while (it) |f| : (it = f.next) if (@intFromPtr(f) == @intFromPtr(slot.ptr)) return true;
        return false;
    }

    /// A slot belongs to the pool if it lies inside a slab, on the slot grid.
    fn owns(self: *CheckedPool, slot: []u8) bool {
        const a = self.pool.alignment.toByteUnits();
        const first = std.mem.alignForward(usize, 16, a); // slab header, as in pool.zig
        var it = self.pool.slabs;
        while (it) |s| : (it = s.next) {
            const base = @intFromPtr(s) + first;
            const p = @intFromPtr(slot.ptr);
            if (p >= base and p < @intFromPtr(s) + s.bytes and (p - base) % self.pool.slot_size == 0) return true;
        }
        return false;
    }

    fn destroy(self: *CheckedPool, slot: []u8) !void {
        if (!self.owns(slot)) return error.NotMine;
        if (self.on_free_list(slot)) return error.DoubleFree;
        self.pool.destroy(slot);
    }
};

pub fn main(init: std.process.Init) !void {
    var buf: [1024]u8 = undefined;
    var fw = std.Io.File.stdout().writer(init.io, &buf);
    const w = &fw.interface;
    defer w.flush() catch {};
    var cp: CheckedPool = .{ .pool = Pool.init(std.heap.page_allocator, 32, .fromByteUnits(8), 8) };
    defer cp.pool.deinit();
    const s = try cp.pool.create();
    try cp.destroy(s);
    try w.writeAll("first destroy: ok\n");
    cp.destroy(s) catch |e| try w.print("second destroy: {s}\n", .{@errorName(e)});
    var stack_slot: [32]u8 = undefined;
    cp.destroy(&stack_slot) catch |e| try w.print("destroy of a stack buffer: {s}\n", .{@errorName(e)});
    const t = try cp.pool.create();
    cp.destroy(t[8..]) catch |e| try w.print("destroy of a pointer into the middle of a slot: {s}\n", .{@errorName(e)});
}
