// Level 2: no library at all. A raw Linux system call through std.os.linux (no libc is linked).
const std = @import("std");
const linux = std.os.linux;

pub fn main() void {
    const msg = "hello, stack\n";
    _ = linux.write(1, msg, msg.len);
}
