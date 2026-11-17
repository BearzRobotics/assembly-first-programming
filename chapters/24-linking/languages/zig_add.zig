// A function in Zig. `export` makes it visible to the linker, with the C calling convention.
export fn zig_add(a: i32, b: i32) i32 {
    return a +% b; // +% is wrapping addition
}
