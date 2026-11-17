// 4.4: a program with a bug to find with a debugger. average() is supposed to print 25 for 10, 20, 30, 40.
const pr = @import("pr.zig");

fn average(values: []const u32) u32 {
    var total: u32 = 0;
    for (values) |v| total += v;
    return total / @as(u32, @intCast(values.len + 1)); // the bug is on this line
}

pub fn main() void {
    const data = [_]u32{ 10, 20, 30, 40 };
    pr.print("average = {d}\n", .{average(&data)});
}
