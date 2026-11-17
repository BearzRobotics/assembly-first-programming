//! A fixed-capacity ring buffer of `u32` over storage the caller provides: no allocator, no I/O, not thread safe.
//! Items leave in the order they entered (first in, first out). Capacity is the length of the storage slice.
const std = @import("std");

/// A first-in first-out queue in a circular buffer. Create it with `init`; all fields are implementation state and are public only
/// because Zig has no private fields: read `len` if you like, never write any of them.
pub const Ring = struct {
    /// The caller's storage; its length is the capacity. Never resized.
    items: []u32,
    /// Index in `items` of the oldest element.
    head: usize = 0,
    /// Number of elements held, 0 to the capacity.
    len: usize = 0,

    /// Make an empty ring over `storage`. `storage` must not be empty (a ring of capacity 0 makes `push` return false and
    /// `pushOverwrite` divide by zero) and must outlive the ring.
    pub fn init(storage: []u32) Ring {
        return .{ .items = storage };
    }

    /// Add `v` at the back. Returns false, and changes nothing, when the ring is full.
    pub fn push(r: *Ring, v: u32) bool {
        if (r.len == r.items.len) return false;
        r.items[(r.head + r.len) % r.items.len] = v;
        r.len += 1;
        return true;
    }

    /// Add `v` at the back even when the ring is full: then the oldest element is dropped to make room and returned.
    /// Returns null when nothing was dropped.
    pub fn pushOverwrite(r: *Ring, v: u32) ?u32 {
        if (r.len < r.items.len) {
            _ = r.push(v);
            return null;
        }
        const old = r.items[r.head];
        r.items[r.head] = v;
        r.head = (r.head + 1) % r.items.len;
        return old;
    }

    /// Remove and return the oldest element, or null when the ring is empty.
    pub fn pop(r: *Ring) ?u32 {
        if (r.len == 0) return null;
        const v = r.items[r.head];
        r.head = (r.head + 1) % r.items.len;
        r.len -= 1;
        return v;
    }

    /// The element `i` places behind the oldest one (0 is the oldest), without removing it; null when `i >= len`.
    pub fn peek(r: *const Ring, i: usize) ?u32 {
        if (i >= r.len) return null;
        return r.items[(r.head + i) % r.items.len];
    }

    /// Forget every element. The storage is not touched.
    pub fn clear(r: *Ring) void {
        r.head = 0;
        r.len = 0;
    }
};
