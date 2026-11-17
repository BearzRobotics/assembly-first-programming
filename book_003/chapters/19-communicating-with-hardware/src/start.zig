//! Entry for every guest of this chapter: the multiboot header, a stack, and the five instructions Zig cannot express.
//! QEMU's -kernel option loads a multiboot ELF at 1 MiB and jumps to _start in 32-bit protected mode, paging off, interrupts off.
const MAGIC: u32 = 0x1BADB002;
const FLAGS: u32 = 0;

export const multiboot_header: [3]u32 align(4) linksection(".multiboot") = .{ MAGIC, FLAGS, 0 -% (MAGIC +% FLAGS) };

export var kernel_stack: [16384]u8 align(16) = undefined;

// Assembly, and why: at the first instruction there is no stack, and a function cannot set up its own.
comptime {
    asm (
        \\.section .text
        \\.global _start
        \\_start:
        \\    lea kernel_stack + 16384, %esp
        \\    call kmain
        \\1:  hlt
        \\    jmp 1b
    );
}

export fn kmain() callconv(.c) void {
    @import("root").main();
}
