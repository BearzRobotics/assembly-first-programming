const std = @import("std");

pub const Ring = struct {
    items: []u32,
    head: usize = 0,
    len: usize = 0,

    pub fn init(storage: []u32) Ring {
        return .{ .items = storage };
    }

    pub fn push(r: *Ring, v: u32) bool {
        if (r.len == r.items.len) return false;
        r.items[(r.head + r.len) % r.items.len] = v;
        r.len += 1;
        return true;
    }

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

    pub fn pop(r: *Ring) ?u32 {
        if (r.len == 0) return null;
        const v = r.items[r.head];
        r.head = (r.head + 1) % r.items.len;
        r.len -= 1;
        return v;
    }

    pub fn peek(r: *const Ring, i: usize) ?u32 {
        if (i >= r.len) return null;
        return r.items[(r.head + i) % r.items.len];
    }

    pub fn clear(r: *Ring) void {
        r.head = 0;
        r.len = 0;
    }
};
