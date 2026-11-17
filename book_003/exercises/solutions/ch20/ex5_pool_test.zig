//! Exercise 5: what does a fixed pool cost? The same two requests in two orders (host test of std.heap.FixedBufferAllocator).
const std = @import("std");

test "10 words then 100 bytes use 140 bytes" {
    var mem: [256]u8 align(8) = undefined;
    var fba = std.heap.FixedBufferAllocator.init(&mem);
    const a = fba.allocator();
    _ = try a.alloc(u32, 10);
    _ = try a.alloc(u8, 100);
    try std.testing.expectEqual(@as(usize, 140), fba.end_index);
}

test "101 bytes then 10 words use 144: three bytes of padding keep the words aligned" {
    var mem: [256]u8 align(8) = undefined;
    var fba = std.heap.FixedBufferAllocator.init(&mem);
    const a = fba.allocator();
    _ = try a.alloc(u8, 101);
    _ = try a.alloc(u32, 10);
    try std.testing.expectEqual(@as(usize, 144), fba.end_index);
}

test "a request that does not fit fails; the pool is unchanged" {
    var mem: [256]u8 align(8) = undefined;
    var fba = std.heap.FixedBufferAllocator.init(&mem);
    const a = fba.allocator();
    _ = try a.alloc(u8, 100);
    try std.testing.expectError(error.OutOfMemory, a.alloc(u8, 200));
    try std.testing.expectEqual(@as(usize, 100), fba.end_index);
}
