// Level 3: the C library. We declare the C function `write` ourselves and link libc (link_libc = true in build.zig).
const std = @import("std");

extern "c" fn write(fd: c_int, buf: [*]const u8, count: usize) isize;

pub fn main() void {
    const msg = "hello, stack\n";
    _ = write(1, msg, msg.len);
}
