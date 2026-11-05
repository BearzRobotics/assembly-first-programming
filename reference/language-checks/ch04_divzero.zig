const std = @import("std");
pub fn main() void {
    var zero: i32 = 0;
    const p: *volatile i32 = &zero;
    const z = p.*;
    std.debug.print("{}\n", .{@divTrunc(@as(i32, 100), z)});
}
