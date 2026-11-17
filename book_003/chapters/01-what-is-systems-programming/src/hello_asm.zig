// Level 1: the instruction itself. Zig cannot name `syscall`, so this one is inline assembly (x86-64 only).
// Linux x86-64 convention: number in rax (write = 1), arguments in rdi, rsi, rdx; the kernel clobbers rcx and r11.
const std = @import("std");

pub fn main() void {
    const msg = "hello, stack\n";
    _ = asm volatile ("syscall"
        : [ret] "={rax}" (-> usize),
        : [number] "{rax}" (1),
          [fd] "{rdi}" (1),
          [buf] "{rsi}" (msg),
          [len] "{rdx}" (msg.len),
        : .{ .rcx = true, .r11 = true, .memory = true });
}
