//! A different runtime for the same compiled Tiny programs: `zc_print` writes unsigned hexadecimal.
//! Same names, same System V calling convention, so `ld` cannot tell the difference. Build:
//!   zig build-obj -O ReleaseSmall -target x86_64-linux-none challenge_rt_hex.zig -femit-bin=rt_hex.o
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

pub export fn zc_print(v: i64) callconv(.c) void {
    var buf: [20]u8 = undefined;
    var i: usize = buf.len;
    i -= 1;
    buf[i] = '\n';
    var u: u64 = @bitCast(v);
    if (u == 0) {
        i -= 1;
        buf[i] = '0';
    }
    while (u != 0) {
        i -= 1;
        buf[i] = "0123456789abcdef"[@as(usize, @intCast(u & 15))];
        u >>= 4;
    }
    i -= 1;
    buf[i] = 'x';
    i -= 1;
    buf[i] = '0';
    _ = linux.write(1, buf[i..].ptr, buf.len - i);
}
