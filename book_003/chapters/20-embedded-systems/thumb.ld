/* A Cortex-M3 (the Stellaris LM3S6965 of QEMU's lm3s6965evb machine): flash at 0, RAM at 0x20000000. Built, not run: see the text. */
ENTRY(reset)
MEMORY { FLASH (rx) : ORIGIN = 0x00000000, LENGTH = 256K  RAM (rwx) : ORIGIN = 0x20000000, LENGTH = 64K }
SECTIONS {
    .vectors : { KEEP(*(.vectors)) } > FLASH
    .text : { *(.text .text.*) *(.rodata .rodata.*) } > FLASH
    __data_load = LOADADDR(.data);
    .data : { __data_start = .; *(.data .data.*) __data_end = .; } > RAM AT > FLASH
    .bss (NOLOAD) : { __bss_start = .; *(.bss .bss.*) *(COMMON) __bss_end = .; } > RAM
    __stack_top = ORIGIN(RAM) + LENGTH(RAM);
}
