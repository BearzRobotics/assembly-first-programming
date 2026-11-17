// ex5: the inline-assembly program of Chapter 31, but the message goes to standard error (fd 2) and the exit status is 3.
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
    const msg = "to standard error\n";
    _ = sys3(1, 2, @intFromPtr(msg), msg.len);      // write(2, ...)
    _ = sys3(60, 3, 0, 0);                          // exit(3)
    unreachable;
}
