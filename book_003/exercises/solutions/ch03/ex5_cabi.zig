// Exercise 5: Zig exports, C calls. zig_max takes two ints and returns the larger.
export fn zig_max(a: c_int, b: c_int) callconv(.c) c_int {
    return if (a > b) a else b;
}
