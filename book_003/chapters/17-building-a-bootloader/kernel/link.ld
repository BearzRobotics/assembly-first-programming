/* The kernel is linked at 1 MiB: physical address = virtual address, because the loader's page tables map memory 1:1. */
ENTRY(kmain)
SECTIONS {
    . = 0x100000;
    .text   : { *(.text .text.*) }
    . = ALIGN(4096);
    .rodata : { *(.rodata .rodata.*) }
    . = ALIGN(4096);
    .data   : { *(.data .data.*) }
    .bss    : { *(.bss .bss.*) *(COMMON) }
    /DISCARD/ : { *(.eh_frame*) *(.note*) *(.comment) }
}
