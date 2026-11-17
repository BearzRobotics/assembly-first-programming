// Exercise 3: the fixed program. The divisor is values.len, not values.len + 1.
const pr = @import("pr.zig");

fn average(values: []const u32) u32 {
    var total: u32 = 0;
    for (values) |v| total += v;
    return total / @as(u32, @intCast(values.len));
}

pub fn main() void {
    const data = [_]u32{ 10, 20, 30, 40 };
    pr.print("average = {d}\n", .{average(&data)});
}
