// Chapter 22: Zig's debug builds check bounds and overflow and print a stack trace when a check fails.
const std = @import("std");
pub fn main() void {
    var table = [_]u32{ 10, 20, 30 };
    var i: usize = 3;
    _ = &i;
    table[i] = 99;                           // index out of bounds: panics in a Debug build
    std.debug.print("{}\n", .{table[0]});
}
