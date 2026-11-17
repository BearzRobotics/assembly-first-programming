// 3.5: calling C from Zig. `zig translate-c` (through the build system) turns shim.h into a Zig module named `c`.
const std = @import("std");
const c = @import("c");
const pr = @import("pr.zig");

extern "c" fn qsort(base: *anyopaque, n: usize, size: usize, cmp: *const fn (*const anyopaque, *const anyopaque) callconv(.c) c_int) void;

// The comparison function must have the C calling convention: it is called by C code.
fn compareInts(a: *const anyopaque, b: *const anyopaque) callconv(.c) c_int {
    const x: *const c_int = @ptrCast(@alignCast(a));
    const y: *const c_int = @ptrCast(@alignCast(b));
    return if (x.* < y.*) -1 else if (x.* > y.*) 1 else 0;
}

pub fn main() void {
    const p: c.point = .{ .x = 1, .y = 2 };
    const q: c.point = .{ .x = 3, .y = 4 };
    pr.print("c.dot(p, q) = {d}\n", .{c.dot(p, q)});
    pr.print("c.strlen(\"systems\") = {d}\n", .{c.strlen("systems")});
    var v = [_]c_int{ 5, 3, 9, 1 };
    qsort(&v, v.len, @sizeOf(c_int), compareInts);
    pr.print("qsort with a Zig comparison function: {d} {d} {d} {d}\n", .{ v[0], v[1], v[2], v[3] });
}
