//! Startup for a Cortex-M3: NO assembly. The processor itself loads the stack pointer from word 0 of the vector table and jumps to the
//! address in word 1 (the reset handler, with the Thumb bit set), so the handler is an ordinary Zig function.
extern var __stack_top: u8;
extern var __bss_start: u8;
extern var __bss_end: u8;
extern var __data_start: u8;
extern var __data_end: u8;
extern const __data_load: u8;

export const vectors: [2]*const anyopaque linksection(".vectors") = .{ &__stack_top, @ptrCast(&reset) };

export fn reset() callconv(.c) noreturn {
    const data_len = @intFromPtr(&__data_end) - @intFromPtr(&__data_start);
    const data: [*]u8 = @ptrCast(&__data_start);
    const load: [*]const u8 = @ptrCast(&__data_load);
    @memcpy(data[0..data_len], load[0..data_len]); // initial values: flash -> RAM
    const bss_len = @intFromPtr(&__bss_end) - @intFromPtr(&__bss_start);
    const bss: [*]u8 = @ptrCast(&__bss_start);
    @memset(bss[0..bss_len], 0);
    @import("root").main();
    while (true) {}
}
