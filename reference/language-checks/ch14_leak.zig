// Chapter 14: Zig's DebugAllocator notices memory that was never freed.
const std = @import("std");
pub fn main() void {
    var gpa: std.heap.DebugAllocator(.{}) = .init;
    const alloc = gpa.allocator();
    _ = alloc.alloc(u8, 100) catch return;   // never freed
    const result = gpa.deinit();
    std.debug.print("DebugAllocator.deinit() reported: {s}\n", .{@tagName(result)});
}
