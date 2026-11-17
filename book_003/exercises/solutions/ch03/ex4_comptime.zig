// Exercise 4: a table of squares built by the compiler, and a generic Matrix whose size is checked at compile time.
const std = @import("std");
const pr = @import("pr.zig");

const squares = blk: {
    var t: [17]u16 = undefined;
    for (&t, 0..) |*e, i| e.* = @intCast(i * i);
    break :blk t;
};

fn Matrix(comptime T: type, comptime R: usize, comptime C: usize) type {
    return struct {
        cells: [R][C]T = std.mem.zeroes([R][C]T),
        const Self = @This();
        fn transpose(self: Self) Matrix(T, C, R) {
            var out: Matrix(T, C, R) = .{};
            for (0..R) |r| for (0..C) |c| {
                out.cells[c][r] = self.cells[r][c];
            };
            return out;
        }
    };
}

comptime {
    std.debug.assert(@sizeOf(Matrix(u8, 2, 3)) == 6);
    std.debug.assert(squares[16] == 256);
}

pub fn main() void {
    var m: Matrix(u8, 2, 3) = .{};
    m.cells = .{ .{ 1, 2, 3 }, .{ 4, 5, 6 } };
    const t = m.transpose();
    pr.print("squares[0..5] = {d} {d} {d} {d} {d}\n", .{ squares[0], squares[1], squares[2], squares[3], squares[4] });
    pr.print("Matrix(u8, 2, 3) is {d} bytes; transposed: [{d} {d}] [{d} {d}] [{d} {d}]\n", .{ @sizeOf(@TypeOf(m)), t.cells[0][0], t.cells[0][1], t.cells[1][0], t.cells[1][1], t.cells[2][0], t.cells[2][1] });
}
