//! Startup for RISC-V (rv32 and rv64) in machine mode: set the stack pointer, clear .bss, call main().
const std = @import("std");
const config = @import("config");

// Assembly, and why: at the first instruction there is no stack, so no Zig function can run yet. Three instructions.
comptime {
    asm (
        \\.section .text.boot
        \\.global _start
        \\_start:
        \\    la sp, __stack_top
        \\    call kmain
        \\1:  wfi
        \\    j 1b
    );
}

extern var __bss_start: u8;
extern var __bss_end: u8;

/// Zero .bss: C and Zig promise that a variable with no initializer starts at zero, and nothing but this loop keeps the promise.
fn clearBss() void {
    const start: [*]u8 = @ptrCast(&__bss_start);
    const len = @intFromPtr(&__bss_end) - @intFromPtr(&__bss_start);
    @memset(start[0..len], 0);
}

/// QEMU's RAM starts out zero, which would hide a missing clearBss(). Real RAM starts with whatever it held (after a reset) or with
/// noise (after power-up). This stands in for that: fill .bss with 0xA5 first.
fn dirtyBss() void {
    const start: [*]u8 = @ptrCast(&__bss_start);
    const len = @intFromPtr(&__bss_end) - @intFromPtr(&__bss_start);
    @memset(start[0..len], 0xA5);
}

export fn kmain() callconv(.c) void {
    if (config.dirty_ram) dirtyBss();
    if (config.clear_bss) clearBss();
    @import("root").main();
}
