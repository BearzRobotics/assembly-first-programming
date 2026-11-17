//! The runtime of Tiny programs: `_start` and `zc_print`. Zig, freestanding, no libc.
//! The only assembly is `_start`: nothing else can run before the stack and the entry point exist.
const std = @import("std");
const linux = std.os.linux;

extern fn zc_main() callconv(.c) i64;

pub export fn _start() callconv(.naked) noreturn {
    asm volatile (
        \\ xorl %ebp, %ebp
        \\ andq $-16, %rsp
        \\ callq zc_main
        \\ xorl %edi, %edi
        \\ movl $231, %eax
        \\ syscall
    );
}

/// print one signed 64-bit integer and a newline
pub export fn zc_print(v: i64) callconv(.c) void {
    var buf: [24]u8 = undefined;
    var i: usize = buf.len;
    i -= 1;
    buf[i] = '\n';
    var u: u64 = if (v < 0) 0 -% @as(u64, @bitCast(v)) else @as(u64, @bitCast(v));
    if (u == 0) {
        i -= 1;
        buf[i] = '0';
    }
    while (u != 0) {
        i -= 1;
        buf[i] = '0' + @as(u8, @intCast(u % 10));
        u /= 10;
    }
    if (v < 0) {
        i -= 1;
        buf[i] = '-';
    }
    _ = linux.write(1, buf[i..].ptr, buf.len - i);
}
