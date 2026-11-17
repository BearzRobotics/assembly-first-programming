//! Exercise 6: prove that Store.open + put + del over a non-empty log never leaks and fails only with OutOfMemory,
//! whichever allocation runs out. Run with: zig test --dep lib -Mroot=ex6_oom_test.zig -Mlib=../../../chapters/27-.../src/lib.zig
const std = @import("std");
const lib = @import("lib");
const SimDisk = lib.simdisk.SimDisk;
const Store = lib.wal.Store(SimDisk, true);

fn scenario(a: std.mem.Allocator, image: []const u8) !void {
    var disk = try SimDisk.fromImage(a, image);
    defer disk.deinit();
    var s = try Store.open(a, &disk, 1);
    defer s.deinit();
    try s.put("new", "value");
    try s.del("old");
}

test "open + put + del survive every possible allocation failure" {
    const a = std.testing.allocator;
    var disk = SimDisk.init(a);
    defer disk.deinit();
    var s = try Store.open(a, &disk, 1);
    defer s.deinit();
    try s.put("old", "1");
    try s.put("keep", "2");
    try s.put("keep", "3");
    try std.testing.checkAllAllocationFailures(a, scenario, .{disk.durable.items});
}
