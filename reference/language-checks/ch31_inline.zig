// Chapter 31: the same program in Zig: `export fn _start` is the entry point, `asm volatile` is the inline assembly.
fn sys3(n: usize, a: usize, b: usize, c: usize) usize {
    return asm volatile ("syscall"
        : [ret] "={rax}" (-> usize),
        : [n] "{rax}" (n),
          [a] "{rdi}" (a),
          [b] "{rsi}" (b),
          [c] "{rdx}" (c),
        : .{ .rcx = true, .r11 = true, .memory = true });
}
pub export fn _start() callconv(.c) noreturn {
    const msg = "hello from Zig inline asm\n";
    _ = sys3(1, 1, @intFromPtr(msg), msg.len);
    _ = sys3(60, 7, 0, 0);
    unreachable;
}
