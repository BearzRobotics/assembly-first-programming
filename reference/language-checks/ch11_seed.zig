const std = @import("std");
pub fn main() void {
    var prng = std.Random.DefaultPrng.init(12345);
    const rand = prng.random();
    std.debug.print("Zig:  {} {} {}\n", .{ rand.intRangeAtMost(u8, 1, 6), rand.intRangeAtMost(u8, 1, 6), rand.intRangeAtMost(u8, 1, 6) });
}
