//! Thread safety by the simplest means: one spin lock around a child allocator.  Correct, and it shows what contention costs
//! (section 7.8); real allocators avoid the shared lock (per-thread arenas, size-class caches: std.heap.smp_allocator).
const std = @import("std");
const Allocator = std.mem.Allocator;
const Alignment = std.mem.Alignment;

pub const Locked = struct {
    child: Allocator,
    state: std.atomic.Value(u32) = .init(0),

    pub fn init(child: Allocator) Locked {
        return .{ .child = child };
    }

    pub fn allocator(self: *Locked) Allocator {
        return .{ .ptr = self, .vtable = &.{ .alloc = alloc, .resize = resize, .remap = remap, .free = free } };
    }

    fn lock(self: *Locked) void {
        while (self.state.cmpxchgWeak(0, 1, .acquire, .monotonic) != null) std.atomic.spinLoopHint();
    }
    fn unlock(self: *Locked) void {
        self.state.store(0, .release);
    }

    fn alloc(ctx: *anyopaque, len: usize, alignment: Alignment, ra: usize) ?[*]u8 {
        const self: *Locked = @ptrCast(@alignCast(ctx));
        self.lock();
        defer self.unlock();
        return self.child.vtable.alloc(self.child.ptr, len, alignment, ra);
    }
    fn resize(ctx: *anyopaque, memory: []u8, alignment: Alignment, new_len: usize, ra: usize) bool {
        const self: *Locked = @ptrCast(@alignCast(ctx));
        self.lock();
        defer self.unlock();
        return self.child.vtable.resize(self.child.ptr, memory, alignment, new_len, ra);
    }
    fn remap(ctx: *anyopaque, memory: []u8, alignment: Alignment, new_len: usize, ra: usize) ?[*]u8 {
        const self: *Locked = @ptrCast(@alignCast(ctx));
        self.lock();
        defer self.unlock();
        return self.child.vtable.remap(self.child.ptr, memory, alignment, new_len, ra);
    }
    fn free(ctx: *anyopaque, memory: []u8, alignment: Alignment, ra: usize) void {
        const self: *Locked = @ptrCast(@alignCast(ctx));
        self.lock();
        defer self.unlock();
        self.child.vtable.free(self.child.ptr, memory, alignment, ra);
    }
};
