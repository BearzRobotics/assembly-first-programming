// Chapter 13: Zig's std.sort and std.sort.binarySearch, with the comparisons counted.
const std = @import("std");
const Counter = struct {
    calls: u64 = 0,
    fn lessThan(self: *Counter, a: u32, b: u32) bool {
        self.calls += 1;
        return a < b;
    }
};
const Target = struct {
    calls: u64 = 0,
    t: u32,
    fn order(self: *Target, item: u32) std.math.Order {
        self.calls += 1;
        return std.math.order(self.t, item);
    }
};
var small: [1000]u32 = undefined;
var big: [1000000]u32 = undefined;
pub fn main() void {
    var x: u32 = 12345;
    for (&small) |*s| {
        x = x *% 1664525 +% 1013904223;
        s.* = x >> 16;
    }
    var c = Counter{};
    std.sort.pdq(u32, &small, &c, Counter.lessThan);
    std.debug.print("Zig  pdq sort 1000 pseudo-random numbers: {} comparisons (sorted: {})\n", .{ c.calls, std.sort.isSorted(u32, &small, {}, std.sort.asc(u32)) });
    var c2 = Counter{};
    var small2: [1000]u32 = undefined;
    x = 12345;
    for (&small2) |*s| {
        x = x *% 1664525 +% 1013904223;
        s.* = x >> 16;
    }
    std.sort.insertion(u32, &small2, &c2, Counter.lessThan);
    std.debug.print("Zig  insertion sort, same numbers:        {} comparisons\n", .{c2.calls});
    for (&big, 0..) |*b, i| b.* = @intCast(2 * i);
    for ([_]u32{ 1999998, 7 }) |t| {
        var tg = Target{ .t = t };
        const r = std.sort.binarySearch(u32, &big, &tg, Target.order);
        std.debug.print("Zig  binarySearch for {} in 1000000: {?}, {} comparisons\n", .{ t, r, tg.calls });
    }
}
