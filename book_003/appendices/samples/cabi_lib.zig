// A Zig function exported with the C calling convention, called from C (cabi_main.c).
export fn zig_add(a: i32, b: i32) callconv(.c) i32 {
    return a + b;
}
export fn zig_sum(p: [*]const u32, n: usize) callconv(.c) u64 {
    var s: u64 = 0;
    for (p[0..n]) |x| s += x;
    return s;
}
