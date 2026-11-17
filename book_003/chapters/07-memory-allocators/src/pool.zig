//! A pool of fixed-size slots, slab by slab.  Free slots form a singly linked list threaded through the slots themselves;
//! create and destroy are a pointer swap.  Slabs come from a backing allocator and are returned on deinit.
const std = @import("std");
const Allocator = std.mem.Allocator;
const Alignment = std.mem.Alignment;

const Slab = struct { next: ?*Slab, bytes: usize };
const slab_header = 16;

pub const poison: u8 = 0xDD;

pub const Pool = struct {
    backing: Allocator,
    slot_size: usize,
    alignment: Alignment,
    slots_per_slab: usize,
    free_list: ?*FreeSlot = null,
    slabs: ?*Slab = null,
    live: usize = 0,
    slab_count: usize = 0,

    const FreeSlot = struct { next: ?*FreeSlot };

    pub fn init(backing: Allocator, slot_size: usize, alignment: Alignment, slots_per_slab: usize) Pool {
        const a = @max(alignment.toByteUnits(), @alignOf(FreeSlot));
        return .{
            .backing = backing,
            .slot_size = std.mem.alignForward(usize, @max(slot_size, @sizeOf(FreeSlot)), a),
            .alignment = .fromByteUnits(a),
            .slots_per_slab = slots_per_slab,
        };
    }

    fn add_slab(self: *Pool) !void {
        const a = self.alignment.toByteUnits();
        const first = std.mem.alignForward(usize, slab_header, a);
        const total = first + self.slot_size * self.slots_per_slab;
        const mem_ptr = self.backing.rawAlloc(total, self.slab_alignment(), 0) orelse return error.OutOfMemory; // runtime alignment: rawAlloc, not alignedAlloc
        const mem = mem_ptr[0..total];
        const s: *Slab = @ptrCast(@alignCast(mem.ptr));
        s.* = .{ .next = self.slabs, .bytes = total };
        self.slabs = s;
        self.slab_count += 1;
        var i = self.slots_per_slab;
        while (i > 0) : (i -= 1) { // push in reverse so that the first slot is handed out first
            const slot: *FreeSlot = @ptrCast(@alignCast(mem.ptr + first + (i - 1) * self.slot_size));
            slot.next = self.free_list;
            self.free_list = slot;
        }
    }

    fn slab_alignment(self: *Pool) Alignment {
        return .fromByteUnits(@max(self.alignment.toByteUnits(), 16));
    }

    pub fn create(self: *Pool) Allocator.Error![]u8 {
        if (self.free_list == null) try self.add_slab();
        const slot = self.free_list.?;
        self.free_list = slot.next;
        self.live += 1;
        const bytes: [*]u8 = @ptrCast(slot);
        return bytes[0..self.slot_size];
    }

    pub fn destroy(self: *Pool, slot: []u8) void {
        std.debug.assert(slot.len == self.slot_size);
        @memset(slot[@sizeOf(FreeSlot)..], poison); // anyone reading a destroyed slot sees 0xDD, not stale data
        const f: *FreeSlot = @ptrCast(@alignCast(slot.ptr));
        f.next = self.free_list;
        self.free_list = f;
        self.live -= 1;
    }

    pub fn deinit(self: *Pool) void {
        var it = self.slabs;
        while (it) |s| {
            const next = s.next;
            const bytes: [*]u8 = @ptrCast(s);
            self.backing.rawFree(bytes[0..s.bytes], self.slab_alignment(), 0);
            it = next;
        }
        self.* = undefined;
    }
};

/// A typed view of a Pool.
pub fn PoolOf(comptime T: type) type {
    return struct {
        pool: Pool,
        const Self = @This();
        pub fn init(backing: Allocator, slots_per_slab: usize) Self {
            return .{ .pool = Pool.init(backing, @sizeOf(T), .of(T), slots_per_slab) };
        }
        pub fn create(self: *Self) !*T {
            const slot = try self.pool.create();
            return @ptrCast(@alignCast(slot.ptr));
        }
        pub fn destroy(self: *Self, p: *T) void {
            const bytes: [*]u8 = @ptrCast(p);
            self.pool.destroy(bytes[0..self.pool.slot_size]);
        }
        pub fn deinit(self: *Self) void {
            self.pool.deinit();
        }
    };
}

test "slots are reused in LIFO order and destroyed slots are poisoned" {
    var pool = Pool.init(std.testing.allocator, 24, .fromByteUnits(8), 4);
    defer pool.deinit();
    const a = try pool.create();
    const b = try pool.create();
    try std.testing.expectEqual(@intFromPtr(a.ptr) + 24, @intFromPtr(b.ptr));
    @memset(a, 7);
    pool.destroy(a);
    try std.testing.expectEqual(poison, a[20]);
    const c = try pool.create();
    try std.testing.expectEqual(@intFromPtr(a.ptr), @intFromPtr(c.ptr));
    try std.testing.expectEqual(@as(usize, 2), pool.live);
    pool.destroy(b);
    pool.destroy(c);
}

test "a second slab appears when the first is full" {
    var pool = PoolOf(u64).init(std.testing.allocator, 2);
    defer pool.deinit();
    const x = try pool.create();
    const y = try pool.create();
    const z = try pool.create();
    try std.testing.expectEqual(@as(usize, 2), pool.pool.slab_count);
    pool.destroy(x);
    pool.destroy(y);
    pool.destroy(z);
}
