//! A general-purpose allocator over one buffer: boundary-tag blocks, an explicit doubly linked free list,
//! first-fit or best-fit, block splitting, immediate coalescing, and alignment up to any power of two.
//!
//! Every block starts with a 16-byte header:  size_used (block size in bytes incl. header; bit 0 = in use)
//! and prev_size (the size of the block just before this one, 0 for the first block).  A free block also
//! keeps `next` and `prev` links in the bytes that would be the payload, so the smallest block is 32 bytes.
const std = @import("std");
const Allocator = std.mem.Allocator;
const Alignment = std.mem.Alignment;

pub const header_size = 16;
pub const min_block = 32;

pub const Policy = enum { first_fit, best_fit };

/// Deliberate faults for the controls: the torture test must reject each of them (section 7.9).
pub const Bug = enum { none, overlap, no_coalesce, stale_prev };

const Header = extern struct {
    size_used: usize,
    prev_size: usize,

    fn size(h: *const Header) usize {
        return h.size_used & ~@as(usize, 1);
    }
    fn used(h: *const Header) bool {
        return h.size_used & 1 != 0;
    }
};

const Free = extern struct {
    h: Header,
    next: ?*Free,
    prev: ?*Free,
};

pub const Stats = struct {
    used_blocks: usize = 0,
    used_bytes: usize = 0, // block sizes, headers included
    free_blocks: usize = 0,
    free_bytes: usize = 0,
    largest_free: usize = 0,
};

pub const FreeList = struct {
    buf: []u8,
    head: ?*Free,
    policy: Policy,
    bug: Bug = .none,

    /// `buffer` must be 16-byte aligned and its length a multiple of 16 and at least 32.
    pub fn init(buffer: []u8, policy: Policy) FreeList {
        std.debug.assert(@intFromPtr(buffer.ptr) % 16 == 0 and buffer.len % 16 == 0 and buffer.len >= min_block);
        const first: *Free = @ptrCast(@alignCast(buffer.ptr));
        first.* = .{ .h = .{ .size_used = buffer.len, .prev_size = 0 }, .next = null, .prev = null };
        return .{ .buf = buffer, .head = first, .policy = policy };
    }

    pub fn allocator(self: *FreeList) Allocator {
        return .{ .ptr = self, .vtable = &.{ .alloc = alloc, .resize = resize, .remap = Allocator.noRemap, .free = free } };
    }

    // ---- the free list ---------------------------------------------------------------------------------

    fn push(self: *FreeList, f: *Free) void {
        f.prev = null;
        f.next = self.head;
        if (self.head) |h| h.prev = f;
        self.head = f;
    }

    fn unlink(self: *FreeList, f: *Free) void {
        if (f.prev) |p| p.next = f.next else self.head = f.next;
        if (f.next) |n| n.prev = f.prev;
    }

    // ---- block arithmetic ------------------------------------------------------------------------------

    fn end(self: *FreeList) usize {
        return @intFromPtr(self.buf.ptr) + self.buf.len;
    }

    fn next_block(self: *FreeList, h: *Header) ?*Header {
        const a = @intFromPtr(h) + h.size();
        return if (a < self.end()) @ptrFromInt(a) else null;
    }

    /// After a block changed its size, the block after it must learn the new size (the boundary tag).
    fn fix_next(self: *FreeList, h: *Header) void {
        if (self.bug == .stale_prev) return;
        if (self.next_block(h)) |n| n.prev_size = h.size();
    }

    // ---- allocation ------------------------------------------------------------------------------------

    /// Where would the payload go if we used block `h` for `align_bytes`?  Returns the front gap (0, or at least min_block)
    /// and the total number of bytes the block must have counting that gap, or null if the block is too small.
    fn fit(h: *Header, need: usize, align_bytes: usize) ?struct { gap: usize, total: usize } {
        const base = @intFromPtr(h);
        var p = std.mem.alignForward(usize, base + header_size, align_bytes);
        if (p != base + header_size and p - header_size - base < min_block) p = std.mem.alignForward(usize, base + header_size + min_block, align_bytes);
        const gap = p - header_size - base;
        if (gap + need > h.size()) return null;
        return .{ .gap = gap, .total = gap + need };
    }

    fn block_need(len: usize, bug: Bug) usize {
        var n = std.mem.alignForward(usize, len, 16) + header_size;
        if (n < min_block) n = min_block;
        if (bug == .overlap and n > min_block) n -= 16; // the fault: forget that payloads are rounded up
        return n;
    }

    fn do_alloc(self: *FreeList, len: usize, alignment: Alignment) ?[*]u8 {
        const align_bytes = @max(alignment.toByteUnits(), 16);
        const need = block_need(len, self.bug);
        var best: ?*Free = null;
        var best_waste: usize = std.math.maxInt(usize);
        var it = self.head;
        while (it) |f| : (it = f.next) {
            const fitted = fit(&f.h, need, align_bytes) orelse continue;
            const waste = f.h.size() - fitted.total;
            if (self.policy == .first_fit) {
                best = f;
                break;
            }
            if (waste < best_waste) {
                best = f;
                best_waste = waste;
                if (waste == 0) break;
            }
        }
        const blk = best orelse return null;
        const fitted = fit(&blk.h, need, align_bytes).?;
        self.unlink(blk);
        var h: *Header = &blk.h;
        if (fitted.gap > 0) { // the front remainder stays free, the used block starts after it
            const front: *Free = blk;
            const rest_size = h.size() - fitted.gap;
            front.h.size_used = fitted.gap;
            self.push(front);
            h = @ptrFromInt(@intFromPtr(front) + fitted.gap);
            h.* = .{ .size_used = rest_size, .prev_size = fitted.gap };
        }
        const have = h.size();
        if (have - need >= min_block) { // split the tail off
            h.size_used = need;
            const tail: *Free = @ptrFromInt(@intFromPtr(h) + need);
            tail.* = .{ .h = .{ .size_used = have - need, .prev_size = need }, .next = null, .prev = null };
            self.fix_next(&tail.h);
            self.push(tail);
        } else {
            self.fix_next(h);
        }
        h.size_used |= 1;
        return @ptrFromInt(@intFromPtr(h) + header_size);
    }

    fn do_free(self: *FreeList, ptr: [*]u8) void {
        var h: *Header = @ptrFromInt(@intFromPtr(ptr) - header_size);
        h.size_used &= ~@as(usize, 1);
        if (self.bug != .no_coalesce) {
            if (self.next_block(h)) |n| if (!n.used()) {
                self.unlink(@ptrCast(@alignCast(n)));
                h.size_used += n.size();
            };
            if (h.prev_size != 0) {
                const p: *Header = @ptrFromInt(@intFromPtr(h) - h.prev_size);
                if (!p.used()) {
                    self.unlink(@ptrCast(@alignCast(p)));
                    p.size_used += h.size();
                    h = p;
                }
            }
        }
        self.fix_next(h);
        self.push(@ptrCast(@alignCast(h)));
    }

    fn do_resize(self: *FreeList, ptr: [*]u8, new_len: usize) bool {
        const h: *Header = @ptrFromInt(@intFromPtr(ptr) - header_size);
        const need = block_need(new_len, .none);
        if (need > h.size()) { // grow: only into a free block right behind us
            const n = self.next_block(h) orelse return false;
            if (n.used() or h.size() + n.size() < need) return false;
            self.unlink(@ptrCast(@alignCast(n)));
            h.size_used += n.size();
        }
        const have = h.size();
        if (have - need >= min_block) { // give the tail back (and merge it with a free block behind it)
            const tail: *Free = @ptrFromInt(@intFromPtr(h) + need);
            h.size_used = need | 1;
            tail.* = .{ .h = .{ .size_used = have - need, .prev_size = need }, .next = null, .prev = null };
            self.fix_next(&tail.h);
            self.do_free(@ptrFromInt(@intFromPtr(tail) + header_size)); // marks free and coalesces forward
        } else {
            self.fix_next(h);
        }
        return true;
    }

    fn alloc(ctx: *anyopaque, len: usize, alignment: Alignment, _: usize) ?[*]u8 {
        const self: *FreeList = @ptrCast(@alignCast(ctx));
        return self.do_alloc(len, alignment);
    }

    fn resize(ctx: *anyopaque, memory: []u8, _: Alignment, new_len: usize, _: usize) bool {
        const self: *FreeList = @ptrCast(@alignCast(ctx));
        return self.do_resize(memory.ptr, new_len);
    }

    fn free(ctx: *anyopaque, memory: []u8, _: Alignment, _: usize) void {
        const self: *FreeList = @ptrCast(@alignCast(ctx));
        self.do_free(memory.ptr);
    }

    // ---- looking inside --------------------------------------------------------------------------------

    pub fn stats(self: *FreeList) Stats {
        var s: Stats = .{};
        var h: ?*Header = @ptrCast(@alignCast(self.buf.ptr));
        while (h) |b| : (h = self.next_block(b)) {
            if (b.used()) {
                s.used_blocks += 1;
                s.used_bytes += b.size();
            } else {
                s.free_blocks += 1;
                s.free_bytes += b.size();
                s.largest_free = @max(s.largest_free, b.size());
            }
        }
        return s;
    }

    /// Walk the buffer block by block and write one line per block: offset, size, state.
    pub fn dump(self: *FreeList, w: *std.Io.Writer) !void {
        const base = @intFromPtr(self.buf.ptr);
        var h: ?*Header = @ptrCast(@alignCast(self.buf.ptr));
        while (h) |b| : (h = self.next_block(b)) {
            try w.print("  +{d:0>4}  {d:>5} bytes  {s}\n", .{ @intFromPtr(b) - base, b.size(), if (b.used()) "used" else "free" });
        }
    }

    /// One character per `cell` bytes of the buffer: '#' if at least half of the cell lies in used blocks, '.' if not.
    pub fn map(self: *FreeList, w: *std.Io.Writer, cell: usize) !void {
        const base = @intFromPtr(self.buf.ptr);
        const cells = self.buf.len / cell;
        var h: ?*Header = @ptrCast(@alignCast(self.buf.ptr));
        var used_in_cell: [256]usize = @splat(0);
        while (h) |b| : (h = self.next_block(b)) {
            if (!b.used()) continue;
            const lo = @intFromPtr(b) - base;
            const hi = lo + b.size();
            var c = lo / cell;
            while (c < cells and c * cell < hi) : (c += 1) used_in_cell[c] += @min(hi, (c + 1) * cell) - @max(lo, c * cell);
        }
        for (used_in_cell[0..cells]) |u| try w.writeByte(if (u * 2 >= cell) '#' else '.');
        try w.writeByte('\n');
    }

    /// The invariants a correct allocator keeps: blocks tile the buffer, prev_size tags are right, no two free blocks touch,
    /// and the free list holds exactly the free blocks.
    pub fn check(self: *FreeList) !void {
        var h: ?*Header = @ptrCast(@alignCast(self.buf.ptr));
        var prev_size: usize = 0;
        var prev_free = false;
        var free_seen: usize = 0;
        var total: usize = 0;
        while (h) |b| : (h = self.next_block(b)) {
            if (b.size() < min_block or b.size() % 16 != 0) return error.BadBlockSize;
            if (b.prev_size != prev_size) return error.BadPrevSize;
            if (!b.used()) {
                if (prev_free) return error.UncoalescedNeighbours;
                free_seen += 1;
            }
            prev_free = !b.used();
            prev_size = b.size();
            total += b.size();
        }
        if (total != self.buf.len) return error.BlocksDoNotTile;
        var listed: usize = 0;
        var it = self.head;
        while (it) |f| : (it = f.next) {
            if (f.h.used()) return error.UsedBlockOnFreeList;
            listed += 1;
        }
        if (listed != free_seen) return error.FreeListMismatch;
    }
};

test "layout after a few allocations" {
    var storage: [1024]u8 align(16) = undefined;
    var fl = FreeList.init(&storage, .first_fit);
    const a = fl.allocator();
    const p = try a.alloc(u8, 100);
    const q = try a.alloc(u8, 200);
    try fl.check();
    try std.testing.expectEqual(@intFromPtr(p.ptr) + 112 + header_size, @intFromPtr(q.ptr)); // 100 rounds up to 112, plus the next header
    a.free(p);
    a.free(q);
    try fl.check();
    const s = fl.stats();
    try std.testing.expectEqual(@as(usize, 1), s.free_blocks);
    try std.testing.expectEqual(@as(usize, 1024), s.largest_free);
}

test "alignment of 64 and 256" {
    var storage: [4096]u8 align(16) = undefined;
    var fl = FreeList.init(&storage, .best_fit);
    const a = fl.allocator();
    const p = try a.alignedAlloc(u8, .fromByteUnits(64), 10);
    const q = try a.alignedAlloc(u8, .fromByteUnits(256), 10);
    try std.testing.expect(@intFromPtr(p.ptr) % 64 == 0 and @intFromPtr(q.ptr) % 256 == 0);
    try fl.check();
    a.free(q);
    a.free(p);
    try fl.check();
    try std.testing.expectEqual(@as(usize, 1), fl.stats().free_blocks);
}
