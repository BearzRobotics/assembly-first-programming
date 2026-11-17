//! ztimer: a set of one-shot timers kept in a binary min-heap.  The library has no clock and no allocator: the caller says what time
//! it is (a number of nanoseconds that never has to be real time) and lends the memory.  That makes it deterministic to test and
//! usable from anywhere (an event loop, a supervisor, a kernel, a test).
//!
//! * Ordering: timers come out earliest deadline first; timers with the same deadline come out in the order they were added.
//! * Handles: `add` returns a `Handle`; `cancel` takes one.  A handle names a *slot* and the *generation* of that slot; when a timer
//!   fires or is cancelled its slot's generation changes, so a handle that is kept too long is detected (`Stale`) instead of
//!   cancelling whatever timer reuses the slot.
//! * Memory: all of it is in the buffer the caller supplies; nothing else is allocated, ever.
const std = @import("std");
const config = @import("config");

pub const Handle = extern struct {
    index: u32,
    generation: u32,
};

pub const Error = error{ Full, Stale, Empty, BadArgument };

const NONE: u32 = 0xFFFF_FFFF;

pub const Slot = extern struct {
    deadline: u64,
    seq: u64,
    user: ?*anyopaque,
    generation: u32,
    heap_pos: u32, // the position in the heap, or NONE when the slot is free
    next_free: u32, // the free list, while the slot is free
    _pad: u32 = 0,
};

pub const Timers = extern struct {
    slots: [*]Slot,
    heap: [*]u32, // slot indices, ordered as a binary min-heap by (deadline, seq)
    capacity: u32,
    len: u32,
    free_head: u32,
    _pad: u32 = 0,
    next_seq: u64,

    /// The number of bytes of memory a set of `capacity` timers needs (the header, the slots, the heap).
    pub fn memory_size(capacity: u32) usize {
        return std.mem.alignForward(usize, @sizeOf(Timers), 16) + @as(usize, capacity) * @sizeOf(Slot) + @as(usize, capacity) * @sizeOf(u32);
    }

    /// Lay a set of timers out in `mem`, which must be 8-byte aligned and at least `memory_size(capacity)` bytes.
    pub fn init(mem: []align(8) u8, capacity: u32) Error!*Timers {
        if (capacity == 0 or capacity == NONE or mem.len < memory_size(capacity)) return error.BadArgument;
        const t: *Timers = @ptrCast(mem.ptr);
        const slots_off = std.mem.alignForward(usize, @sizeOf(Timers), 16);
        t.slots = @ptrCast(@alignCast(mem.ptr + slots_off));
        t.heap = @ptrCast(@alignCast(mem.ptr + slots_off + @as(usize, capacity) * @sizeOf(Slot)));
        t.capacity = capacity;
        t.len = 0;
        t.next_seq = 0;
        t.free_head = 0;
        for (0..capacity) |i| {
            t.slots[i] = .{ .deadline = 0, .seq = 0, .user = null, .generation = 1, .heap_pos = NONE, .next_free = if (i + 1 < capacity) @intCast(i + 1) else NONE };
        }
        return t;
    }

    pub fn count(t: *const Timers) u32 {
        return t.len;
    }

    // (deadline, seq) order; the control kernel `unstable_ties` compares the deadline only
    fn before(t: *const Timers, a: u32, b: u32) bool {
        const x = t.slots[a];
        const y = t.slots[b];
        if (x.deadline != y.deadline) return x.deadline < y.deadline;
        if (config.fault == .unstable_ties) return false;
        return x.seq < y.seq;
    }

    fn place(t: *Timers, pos: u32, slot: u32) void {
        t.heap[pos] = slot;
        t.slots[slot].heap_pos = pos;
    }

    fn sift_up(t: *Timers, start: u32) void {
        var pos = start;
        const slot = t.heap[pos];
        while (pos > 0) {
            const parent = (pos - 1) / 2;
            if (!t.before(slot, t.heap[parent])) break;
            t.place(pos, t.heap[parent]);
            pos = parent;
        }
        t.place(pos, slot);
    }

    fn sift_down(t: *Timers, start: u32) void {
        var pos = start;
        const slot = t.heap[pos];
        while (true) {
            var child = 2 * pos + 1;
            if (child >= t.len) break;
            if (child + 1 < t.len and t.before(t.heap[child + 1], t.heap[child])) child += 1;
            if (!t.before(t.heap[child], slot)) break;
            t.place(pos, t.heap[child]);
            pos = child;
        }
        t.place(pos, slot);
    }

    /// Remove the entry at heap position `pos` and give its slot back (and change the slot's generation).
    fn remove_at(t: *Timers, pos: u32) void {
        const slot = t.heap[pos];
        t.len -= 1;
        if (pos != t.len) {
            t.place(pos, t.heap[t.len]);
            t.sift_down(pos);
            t.sift_up(pos);
        }
        const s = &t.slots[slot];
        s.heap_pos = NONE;
        s.user = null;
        if (config.fault != .no_generation) {
            s.generation +%= 1;
            if (s.generation == 0) s.generation = 1; // 0 is never a generation: the all-zero handle is never valid
        }
        s.next_free = t.free_head;
        t.free_head = slot;
    }

    pub fn add(t: *Timers, deadline: u64, user: ?*anyopaque) Error!Handle {
        if (t.free_head == NONE) return error.Full;
        const slot = t.free_head;
        const s = &t.slots[slot];
        t.free_head = s.next_free;
        s.deadline = deadline;
        s.seq = t.next_seq;
        s.user = user;
        t.next_seq += 1;
        t.heap[t.len] = slot;
        s.heap_pos = t.len;
        t.len += 1;
        t.sift_up(s.heap_pos);
        return .{ .index = slot, .generation = s.generation };
    }

    pub fn cancel(t: *Timers, h: Handle) Error!void {
        if (h.index >= t.capacity) return error.Stale;
        const s = &t.slots[h.index];
        if (s.generation != h.generation or s.heap_pos == NONE) return error.Stale;
        if (config.fault == .leak_on_cancel) { // the control kernel: the slot is taken out of the heap but never returned
            const pos = s.heap_pos;
            const slot = t.heap[pos];
            t.len -= 1;
            if (pos != t.len) {
                t.place(pos, t.heap[t.len]);
                t.sift_down(pos);
                t.sift_up(pos);
            }
            t.slots[slot].heap_pos = NONE;
            t.slots[slot].generation +%= 1;
            return;
        }
        t.remove_at(s.heap_pos);
    }

    /// The deadline of the earliest timer.
    pub fn next_deadline(t: *const Timers) Error!u64 {
        if (t.len == 0) return error.Empty;
        return t.slots[t.heap[0]].deadline;
    }

    pub const Fired = struct { user: ?*anyopaque, handle: Handle };

    /// Remove and return the earliest timer if its deadline is at or before `now`; `error.Empty` if no timer is due.
    pub fn pop_expired(t: *Timers, now: u64) Error!Fired {
        if (t.len == 0) return error.Empty;
        const slot = t.heap[0];
        const s = t.slots[slot];
        if (s.deadline > now) return error.Empty;
        const fired = Fired{ .user = s.user, .handle = .{ .index = slot, .generation = s.generation } };
        t.remove_at(0);
        return fired;
    }
};

// ---------------------------------------------------------------------------------------------------------------------------

test "timers come out in deadline order, ties in the order they were added" {
    var buf: [Timers.memory_size(8)]u8 align(16) = undefined;
    const t = try Timers.init(&buf, 8);
    _ = try t.add(30, @ptrFromInt(1));
    _ = try t.add(10, @ptrFromInt(2));
    _ = try t.add(20, @ptrFromInt(3));
    _ = try t.add(10, @ptrFromInt(4));
    _ = try t.add(10, @ptrFromInt(5));
    try std.testing.expectEqual(@as(u64, 10), try t.next_deadline());
    var order: [5]usize = undefined;
    for (&order) |*o| o.* = @intFromPtr((try t.pop_expired(100)).user);
    try std.testing.expectEqualSlices(usize, &.{ 2, 4, 5, 3, 1 }, &order);
    try std.testing.expectError(error.Empty, t.pop_expired(100));
    try std.testing.expectError(error.Empty, t.next_deadline());
}

test "a timer that is not due stays" {
    var buf: [Timers.memory_size(2)]u8 align(16) = undefined;
    const t = try Timers.init(&buf, 2);
    _ = try t.add(50, null);
    try std.testing.expectError(error.Empty, t.pop_expired(49));
    _ = try t.pop_expired(50);
}

test "a full set refuses, and cancelling makes room" {
    var buf: [Timers.memory_size(2)]u8 align(16) = undefined;
    const t = try Timers.init(&buf, 2);
    const a = try t.add(1, null);
    _ = try t.add(2, null);
    try std.testing.expectError(error.Full, t.add(3, null));
    try t.cancel(a);
    _ = try t.add(3, null);
    try std.testing.expectEqual(@as(u32, 2), t.count());
}

test "a stale handle is refused, even when its slot is reused" {
    var buf: [Timers.memory_size(1)]u8 align(16) = undefined;
    const t = try Timers.init(&buf, 1);
    const a = try t.add(1, null);
    try t.cancel(a);
    try std.testing.expectError(error.Stale, t.cancel(a)); // twice
    const b = try t.add(2, null); // the same slot, a new generation
    try std.testing.expectEqual(a.index, b.index);
    try std.testing.expect(a.generation != b.generation);
    try std.testing.expectError(error.Stale, t.cancel(a)); // the old handle must not cancel the new timer
    try t.cancel(b);
    const c = try t.add(1, null);
    _ = try t.pop_expired(5);
    try std.testing.expectError(error.Stale, t.cancel(c)); // fired timers are gone too
}

test "bad arguments" {
    var buf: [Timers.memory_size(4)]u8 align(16) = undefined;
    try std.testing.expectError(error.BadArgument, Timers.init(buf[0 .. buf.len - 1], 4));
    try std.testing.expectError(error.BadArgument, Timers.init(&buf, 0));
    const t = try Timers.init(&buf, 4);
    try std.testing.expectError(error.Stale, t.cancel(.{ .index = 99, .generation = 1 }));
    try std.testing.expectError(error.Stale, t.cancel(.{ .index = 0, .generation = 0 }));
}

test "random operations agree with a list" {
    var buf: [Timers.memory_size(16)]u8 align(16) = undefined;
    const t = try Timers.init(&buf, 16);
    var prng = std.Random.DefaultPrng.init(12345);
    const r = prng.random();
    const Entry = struct { deadline: u64, seq: u64, alive: bool, h: Handle };
    var model: [4000]Entry = undefined;
    var n: usize = 0;
    var alive: u32 = 0;
    var seq: u64 = 0;
    for (0..3000) |_| {
        switch (r.uintLessThan(u8, 4)) {
            0, 1 => {
                const d = r.uintLessThan(u64, 25);
                if (t.add(d, null)) |h| {
                    model[n] = .{ .deadline = d, .seq = seq, .alive = true, .h = h };
                    n += 1;
                    seq += 1;
                    alive += 1;
                } else |_| try std.testing.expectEqual(@as(u32, 16), alive);
            },
            2 => if (n > 0) {
                const k = r.uintLessThan(usize, n);
                const was = model[k].alive;
                if (t.cancel(model[k].h)) |_| {
                    try std.testing.expect(was);
                    model[k].alive = false;
                    alive -= 1;
                } else |_| try std.testing.expect(!was);
            },
            else => {
                const now = r.uintLessThan(u64, 25);
                var best: ?usize = null;
                for (model[0..n], 0..) |e, i| {
                    if (!e.alive or e.deadline > now) continue;
                    if (best == null or e.deadline < model[best.?].deadline or (e.deadline == model[best.?].deadline and e.seq < model[best.?].seq)) best = i;
                }
                if (t.pop_expired(now)) |f| {
                    try std.testing.expect(best != null);
                    try std.testing.expectEqual(model[best.?].h, f.handle);
                    model[best.?].alive = false;
                    alive -= 1;
                } else |_| try std.testing.expect(best == null);
            },
        }
        try std.testing.expectEqual(alive, t.count());
    }
}
