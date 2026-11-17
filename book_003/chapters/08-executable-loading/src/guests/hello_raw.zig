//! The smallest Linux program Zig can build: no standard-library start-up, no main, no C library.
//! The kernel jumps to `_start` with the stack pointer at argc; we write one line and exit.  The only assembly is the three
//! instructions that a `callconv(.naked)` entry point needs (there is no stack frame yet, so no Zig function can be the entry).
const std = @import("std");
const linux = std.os.linux;

pub export fn _start() callconv(.naked) noreturn {
    asm volatile (
        \\ xorl %%ebp, %%ebp
        \\ andq $-16, %%rsp
        \\ callq %[entry:P]
        :
        : [entry] "X" (&entry),
    );
}

fn entry() callconv(.c) noreturn {
    const msg = "hello from a program that nobody linked a runtime into\n";
    _ = linux.write(1, msg, msg.len);
    linux.exit(7);
}
