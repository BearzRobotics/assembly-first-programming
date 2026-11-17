//! Startup for the ATmega328P: the reset vector, the stack, the zero register, .data copied from flash, .bss cleared, then main().
// Assembly, and why: a Harvard machine keeps code and initial data in flash and variables in RAM, and the processor cannot execute
// "load from flash" as an ordinary load: the copy needs the LPM instruction, which Zig has no way to emit.
comptime {
    asm (
        \\.section .vectors,"ax"
        \\.global _start
        \\_start:
        \\    jmp __reset
        \\.section .text
        \\__reset:
        \\    clr r1                      ; the compiler keeps r1 = 0 (the "zero register")
        \\    ldi r28, 0xFF
        \\    ldi r29, 0x08
        \\    out 0x3e, r29               ; SPH, SPL: the stack starts at the top of RAM (0x08FF)
        \\    out 0x3d, r28
        \\    ldi r30, lo8(__data_load)   ; Z = where .data sits in flash
        \\    ldi r31, hi8(__data_load)
        \\    ldi r26, lo8(__data_start)  ; X = where it must go in RAM
        \\    ldi r27, hi8(__data_start)
        \\    rjmp 2f
        \\1:  lpm r0, Z+
        \\    st X+, r0
        \\2:  cpi r26, lo8(__data_end)
        \\    ldi r24, hi8(__data_end)
        \\    cpc r27, r24
        \\    brne 1b
        \\    ldi r26, lo8(__bss_start)   ; X = .bss, clear it
        \\    ldi r27, hi8(__bss_start)
        \\    rjmp 4f
        \\3:  st X+, r1
        \\4:  cpi r26, lo8(__bss_end)
        \\    ldi r24, hi8(__bss_end)
        \\    cpc r27, r24
        \\    brne 3b
        \\    jmp avr_main
    );
}

export fn avr_main() callconv(.c) noreturn {
    @import("root").main();
    while (true) {}
}
