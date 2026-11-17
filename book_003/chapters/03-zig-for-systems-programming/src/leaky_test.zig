// 3.9: std.testing.allocator is a leak detector. This test is WRONG on purpose: it never frees. `zig test` reports it as a failure.
const std = @import("std");

test "forgets to free" {
    const p = try std.testing.allocator.alloc(u8, 16);
    p[0] = 1;
}

test "frees what it allocates" {
    const p = try std.testing.allocator.alloc(u8, 16);
    defer std.testing.allocator.free(p);
    p[0] = 1;
}
