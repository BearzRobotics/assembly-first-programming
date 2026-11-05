const std = @import("std");
pub fn main() void {
    var one: u8 = 1;
    const p: *volatile u8 = &one; // reading through a volatile pointer keeps the value a run-time value
    const y = p.*;
    const x: u8 = 255;
    std.debug.print("wrapping +%: {}\n", .{x +% y});
    std.debug.print("x + y:       {}\n", .{x + y});
}
