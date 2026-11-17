# Ring: a short guide

`Ring` is a first-in first-out queue of `u32` that lives in storage you provide. It never allocates, which makes it usable where
allocation is not allowed; the price is a fixed capacity, and what to do when it is full is your decision:
`push` refuses, `pushOverwrite` drops the oldest.

<!-- example: ring_fifo -->
```zig
test "first in, first out" {
    var storage: [3]u32 = undefined;
    var r = ring.Ring.init(&storage);
    try std.testing.expect(r.push(1));
    try std.testing.expect(r.push(2));
    try std.testing.expectEqual(@as(?u32, 1), r.pop());
    try std.testing.expectEqual(@as(?u32, 2), r.pop());
    try std.testing.expectEqual(@as(?u32, null), r.pop());
}
```

<!-- example: ring_full -->
```zig
test "a full ring refuses or overwrites" {
    var storage: [2]u32 = undefined;
    var r = ring.Ring.init(&storage);
    _ = r.push(10);
    _ = r.push(20);
    try std.testing.expect(!r.push(30)); // full: nothing changed
    try std.testing.expectEqual(@as(?u32, 10), r.pushOverwrite(30)); // the oldest was dropped
    try std.testing.expectEqual(@as(?u32, 20), r.peek(0));
    try std.testing.expectEqual(@as(?u32, 30), r.peek(1));
}
```

Not thread safe: two threads need a lock around every call.
