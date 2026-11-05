// Chapter 14: Zig's page_allocator, between two markers on standard error.
const std = @import("std");
pub fn main() !void {
    std.debug.print("== alloc 100 bytes\n", .{});
    const a = try std.heap.page_allocator.alloc(u8, 100);
    std.debug.print("== free\n", .{});
    std.heap.page_allocator.free(a);
    std.debug.print("== done\n", .{});
}
