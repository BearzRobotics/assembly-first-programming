// Chapter 14: Zig makes the allocator an explicit argument. page_allocator is mmap per allocation; the
// DebugAllocator reports a leak when the program ends; ArrayList grows its capacity as we push.
const std = @import("std");
pub fn main() !void {
    // 1) page_allocator: every alloc/free is a system call (compare with this chapter's mem_alloc)
    const a = try std.heap.page_allocator.alloc(u8, 100);
    std.heap.page_allocator.free(a);
    // 2) ArrayList growth
    var list: std.ArrayList(u32) = .empty;
    defer list.deinit(std.heap.page_allocator);
    var last: usize = list.capacity;
    std.debug.print("Zig ArrayList(u32) capacity as we append 1..=70: {}", .{last});
    var i: u32 = 1;
    while (i <= 70) : (i += 1) {
        try list.append(std.heap.page_allocator, i);
        if (list.capacity != last) {
            last = list.capacity;
            std.debug.print(" -> {} (at len {})", .{ last, list.items.len });
        }
    }
    std.debug.print("\n", .{});
}
