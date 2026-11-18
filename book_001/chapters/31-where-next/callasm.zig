// callasm.zig - Zig calling the assembly function add3 of add3.x86_64.s (System V convention: the same one Chapter 25 used with C).
// Build:  llvm-mc -filetype=obj -triple=x86_64-linux-gnu add3.x86_64.s -o add3.x86_64.o
//         zig build-exe callasm.zig add3.x86_64.o -femit-bin=callasm
const std = @import("std");
extern fn add3(a: i32, b: i32, c: i32) callconv(.c) i32;   // the declaration is the contract: Zig cannot check it against the assembly
pub fn main() void {
    std.debug.print("add3(1, 2, 3) = {d}; add3(-5, 2, 1) = {d}\n", .{ add3(1, 2, 3), add3(-5, 2, 1) });
}
