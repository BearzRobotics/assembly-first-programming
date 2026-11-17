// Documentation exercise: ask the page allocator for 100 bytes and watch which system call (and what length) it makes.
const std = @import("std");

pub fn main() !void {
    const a = std.heap.page_allocator;
    const p = try a.alloc(u8, 100);
    defer a.free(p);
    p[0] = 1;
}
