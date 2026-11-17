// The checker's tests for the challenge: they import the reader's ring.zig (here, our solution) and know nothing else.
const std = @import("std");
const Ring = @import("challenge_ring.zig").Ring;

test "empty ring" {
    var r = Ring(u8, 4).init();
    try std.testing.expectEqual(@as(usize, 0), r.len());
    try std.testing.expect(r.pop() == null);
    try std.testing.expect(!r.isFull());
}
test "fill, overflow, drain in order" {
    var r = Ring(u8, 3).init();
    try r.push(1);
    try r.push(2);
    try r.push(3);
    try std.testing.expect(r.isFull());
    try std.testing.expectError(error.Full, r.push(4));
    try std.testing.expectEqual(@as(?u8, 1), r.pop());
    try std.testing.expectEqual(@as(?u8, 2), r.pop());
    try std.testing.expectEqual(@as(?u8, 3), r.pop());
    try std.testing.expect(r.pop() == null);
}
test "wraps around many times" {
    var r = Ring(u32, 4).init();
    var next_in: u32 = 0;
    var next_out: u32 = 0;
    for (0..1000) |_| {
        while (!r.isFull()) : (next_in += 1) try r.push(next_in);
        for (0..3) |_| {
            try std.testing.expectEqual(@as(?u32, next_out), r.pop());
            next_out += 1;
        }
    }
}
test "different types, different sizes" {
    try std.testing.expect(@sizeOf(Ring(u8, 4)) <= 24);
    var r = Ring([2]u16, 2).init();
    try r.push(.{ 7, 8 });
    try std.testing.expectEqual(@as(?[2]u16, .{ 7, 8 }), r.pop());
}
