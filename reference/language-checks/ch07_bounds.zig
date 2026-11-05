const std = @import("std");
pub fn main() void {
    const a = [3]i32{ 10, 20, 30 };
    var i: usize = 5;
    const p: *volatile usize = &i;
    std.debug.print("{}\n", .{a[p.*]});
}
