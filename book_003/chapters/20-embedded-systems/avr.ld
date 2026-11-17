/* ATmega328P (Arduino Uno): 32 KiB of flash (program memory) at 0, 2 KiB of RAM (data memory) at 0x800100 in the linker's view. */
ENTRY(_start)
MEMORY { FLASH (rx) : ORIGIN = 0, LENGTH = 32K  RAM (rw) : ORIGIN = 0x800100, LENGTH = 2K }
SECTIONS {
    /* one output section for the vector table and the code: the simulator (and some programmers) take the flash image from .text */
    .text 0 : { KEEP(*(.vectors)) *(.text .text.*) } > FLASH
    .data : { __data_start = .; *(.data .data.*) *(.rodata .rodata.*) __data_end = .; } > RAM AT > FLASH
    __data_load = LOADADDR(.data);
    .bss (NOLOAD) : { __bss_start = .; *(.bss .bss.*) __bss_end = .; } > RAM
}
