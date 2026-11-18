const std = @import("std");
extern fn max2(a: i32, b: i32) callconv(.c) i32;
pub fn main() void {
    std.debug.print("max2(3, 9) = {d}; max2(9, 3) = {d}; max2(-1, -5) = {d}\n", .{ max2(3, 9), max2(9, 3), max2(-1, -5) });
}
