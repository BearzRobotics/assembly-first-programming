//! An arena: allocation is a pointer bump inside a chunk, individual frees are (almost) no-ops, and the whole arena is
//! released at once.  Chunks come from a backing allocator, newest first on a singly linked list.
const std = @import("std");
const Allocator = std.mem.Allocator;
const Alignment = std.mem.Alignment;

const Chunk = struct {
    prev: ?*Chunk,
    total: usize, // bytes of the whole chunk, header included
    end_index: usize, // bytes handed out so far, counted from the chunk's first byte after the header
};
const chunk_header = std.mem.alignForward(usize, @sizeOf(Chunk), 16);

pub const Arena = struct {
    backing: Allocator,
    chunk_size: usize,
    newest: ?*Chunk = null,
    chunk_count: usize = 0,

    pub fn init(backing: Allocator, chunk_size: usize) Arena {
        return .{ .backing = backing, .chunk_size = chunk_size };
    }

    pub fn allocator(self: *Arena) Allocator {
        return .{ .ptr = self, .vtable = &.{ .alloc = alloc, .resize = resize, .remap = Allocator.noRemap, .free = free } };
    }

    fn base(c: *Chunk) usize {
        return @intFromPtr(c) + chunk_header;
    }

    fn new_chunk(self: *Arena, need: usize) ?*Chunk {
        const total = @max(self.chunk_size, need + chunk_header);
        const mem = self.backing.alignedAlloc(u8, .fromByteUnits(16), total) catch return null;
        const c: *Chunk = @ptrCast(@alignCast(mem.ptr));
        c.* = .{ .prev = self.newest, .total = total, .end_index = 0 };
        self.newest = c;
        self.chunk_count += 1;
        return c;
    }

    fn alloc(ctx: *anyopaque, len: usize, alignment: Alignment, _: usize) ?[*]u8 {
        const self: *Arena = @ptrCast(@alignCast(ctx));
        const a = alignment.toByteUnits();
        if (self.newest) |c| {
            const start = std.mem.alignForward(usize, base(c) + c.end_index, a);
            if (start + len <= base(c) + (c.total - chunk_header)) {
                c.end_index = start + len - base(c);
                return @ptrFromInt(start);
            }
        }
        const c = self.new_chunk(len + a) orelse return null; // worst case the alignment wastes a-1 bytes
        const start = std.mem.alignForward(usize, base(c), a);
        c.end_index = start + len - base(c);
        return @ptrFromInt(start);
    }

    fn is_last(self: *Arena, memory: []u8) bool {
        const c = self.newest orelse return false;
        return @intFromPtr(memory.ptr) + memory.len == base(c) + c.end_index;
    }

    /// Only the most recent allocation can grow or shrink in place.
    fn resize(ctx: *anyopaque, memory: []u8, _: Alignment, new_len: usize, _: usize) bool {
        const self: *Arena = @ptrCast(@alignCast(ctx));
        if (!self.is_last(memory)) return new_len <= memory.len; // shrinking in place is always possible; the tail is just wasted
        const c = self.newest.?;
        if (@intFromPtr(memory.ptr) + new_len > base(c) + (c.total - chunk_header)) return false;
        c.end_index = @intFromPtr(memory.ptr) + new_len - base(c);
        return true;
    }

    /// Freeing the most recent allocation rolls the pointer back; any other free does nothing.
    fn free(ctx: *anyopaque, memory: []u8, _: Alignment, _: usize) void {
        const self: *Arena = @ptrCast(@alignCast(ctx));
        if (self.is_last(memory)) self.newest.?.end_index -= memory.len;
    }

    /// Bytes handed out and bytes held, over all chunks.
    pub fn usage(self: *Arena) struct { used: usize, held: usize } {
        var used: usize = 0;
        var held: usize = 0;
        var it = self.newest;
        while (it) |c| : (it = c.prev) {
            used += c.end_index;
            held += c.total;
        }
        return .{ .used = used, .held = held };
    }

    /// Forget everything allocated, keep the oldest chunk for reuse and give the others back.
    pub fn reset(self: *Arena) void {
        var it = self.newest;
        var keep: ?*Chunk = null;
        while (it) |c| {
            const prev = c.prev;
            if (prev == null) {
                keep = c;
            } else self.backing.free(@as([*]align(16) u8, @ptrCast(@alignCast(c)))[0..c.total]);
            it = prev;
        }
        self.newest = keep;
        self.chunk_count = if (keep != null) 1 else 0;
        if (keep) |c| {
            c.prev = null;
            c.end_index = 0;
        }
    }

    pub fn deinit(self: *Arena) void {
        self.reset();
        if (self.newest) |c| self.backing.free(@as([*]align(16) u8, @ptrCast(@alignCast(c)))[0..c.total]);
        self.newest = null;
        self.chunk_count = 0;
    }
};

test "bump, chunk growth, reset" {
    var arena = Arena.init(std.testing.allocator, 256);
    defer arena.deinit();
    const a = arena.allocator();
    const x = try a.alloc(u8, 100);
    const y = try a.alloc(u8, 100);
    try std.testing.expectEqual(@intFromPtr(x.ptr) + 100, @intFromPtr(y.ptr));
    _ = try a.alloc(u8, 100); // does not fit in the rest of the chunk: a second chunk
    try std.testing.expectEqual(@as(usize, 2), arena.chunk_count);
    arena.reset();
    try std.testing.expectEqual(@as(usize, 1), arena.chunk_count);
    try std.testing.expectEqual(@as(usize, 0), arena.usage().used);
}

test "only the last allocation resizes in place" {
    var arena = Arena.init(std.testing.allocator, 1024);
    defer arena.deinit();
    const a = arena.allocator();
    const x = try a.alloc(u8, 16);
    const y = try a.alloc(u8, 16);
    try std.testing.expect(!a.resize(x, 32));
    try std.testing.expect(a.resize(y, 64));
}
