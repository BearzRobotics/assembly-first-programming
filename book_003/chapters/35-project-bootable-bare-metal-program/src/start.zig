//! The first instructions.  QEMU's -kernel option loads a Multiboot ELF at 1 MiB and jumps to _start in 32-bit protected
//! mode, paging off, interrupts off, with the Multiboot magic in EAX and the address of the boot-information structure in EBX.
const MAGIC: u32 = 0x1BADB002;
const FLAGS: u32 = 0x00000002; // bit 1: please fill in the memory map

export const multiboot_header: [3]u32 align(4) linksection(".multiboot") = .{ MAGIC, FLAGS, 0 -% (MAGIC +% FLAGS) };

export var kernel_stack: [16384]u8 align(16) = undefined;
export var boot_magic: u32 = 0;
export var boot_info: u32 = 0;

// Assembly, and why: at the first instruction there is no stack, and a function cannot set up its own; the two values the
// boot loader left in registers must be saved before any compiled code can overwrite them.
comptime {
    asm (
        \\.section .text
        \\.global _start
        \\_start:
        \\    cli
        \\    mov %eax, boot_magic
        \\    mov %ebx, boot_info
        \\    lea kernel_stack + 16384, %esp
        \\    xor %ebp, %ebp
        \\    call kmain
        \\1:  hlt
        \\    jmp 1b
    );
}
