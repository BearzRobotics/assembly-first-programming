// ch25_call.zig: Zig calling the assembly functions of mathlib.asm (and libc's puts) through the C ABI.
const std = @import("std");

const MinMax = extern struct { min: c_long, max: c_long };

extern fn puts(s: [*:0]const u8) c_int;
extern fn fflush(stream: ?*anyopaque) c_int; // libc buffers its own output
extern fn sum_ints(values: [*]const c_int, count: usize) c_long;
extern fn clamp(x: c_int, low: c_int, high: c_int) c_int;
extern fn min_max(values: [*]const c_long, count: usize) MinMax;

pub fn main() void {
    const scores = [_]c_int{ 14, 9, 17, 3, 12, 18, 8 };
    const big = [_]c_long{ 40, -7, 1_000_000_000_000, 5 };
    _ = puts("hello from Zig through libc");
    _ = fflush(null);
    std.debug.print("sum_ints = {d}\n", .{sum_ints(&scores, scores.len)});
    std.debug.print("clamp(25,3,18) = {d}\n", .{clamp(25, 3, 18)});
    const mm = min_max(&big, big.len);
    std.debug.print("min_max = {d} .. {d}\n", .{ mm.min, mm.max });
}
