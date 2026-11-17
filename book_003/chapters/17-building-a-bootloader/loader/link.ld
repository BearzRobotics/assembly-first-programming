/* The loader is loaded by entry.s at 0x8E00: the flat file starts with the first byte of _start. */
ENTRY(_start)
SECTIONS {
    . = 0x8E00;
    .text   : { *(.text._start) *(.text .text.*) }
    .rodata : { *(.rodata .rodata.*) }
    .data   : { *(.data .data.*) }
    __bss_start = .;
    .bss    : { *(.bss .bss.*) *(COMMON) }
    __bss_end = .;
    /DISCARD/ : { *(.eh_frame*) *(.note*) *(.comment) }
}
