// Exercise 1: predict, then print. Four structs with the same fields in different orders and kinds.
const std = @import("std");
const pr = @import("pr.zig");

const A = struct { a: u16, b: u8, c: u32, d: u8 };
const E = extern struct { a: u16, b: u8, c: u32, d: u8 };
const P = packed struct { a: u16, b: u8, c: u32, d: u8 };
const Q = packed struct { flag: bool, kind: u3, rest: u4 };

pub fn main() void {
    pr.print("struct        size {d:>2}\n", .{@sizeOf(A)});
    pr.print("extern struct size {d:>2}, offsets {d} {d} {d} {d}\n", .{ @sizeOf(E), @offsetOf(E, "a"), @offsetOf(E, "b"), @offsetOf(E, "c"), @offsetOf(E, "d") });
    pr.print("packed struct size {d:>2} ({d} bits)\n", .{ @sizeOf(P), @bitSizeOf(P) });
    pr.print("Q: {d} bits in {d} byte(s)\n", .{ @bitSizeOf(Q), @sizeOf(Q) });
}
