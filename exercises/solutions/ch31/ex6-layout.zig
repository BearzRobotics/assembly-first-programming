const std = @import("std");
const A = extern struct { a: u8, b: u16, c: u8, d: u32, e: u8 };
const B = struct { a: u8, b: u16, c: u8, d: u32, e: u8 };
pub fn main() void {
    std.debug.print("Zig extern size {d}\n", .{@sizeOf(A)});
    std.debug.print("Zig plain size {d}\n", .{@sizeOf(B)});
}
