// 3.5: Zig can BE the C library. `export` gives a function a C symbol; `callconv(.c)` gives it the platform's C calling
// convention. A C program can then link this code without knowing it was written in Zig.
const std = @import("std");

export fn zig_add(a: c_int, b: c_int) callconv(.c) c_int {
    return a + b;
}

/// CRC-32 (the same polynomial as Chapter 3's comptime table), over a buffer the caller owns.
export fn zig_crc32(data: [*]const u8, len: usize) callconv(.c) u32 {
    return std.hash.Crc32.hash(data[0..len]);
}
