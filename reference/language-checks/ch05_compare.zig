const std = @import("std");
pub fn main() void {
    const a: i32 = -1;
    const b: u32 = 1;
    std.debug.print("{}\n", .{a < b});
}
