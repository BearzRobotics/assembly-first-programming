/* RISC-V "virt" machine: RAM starts at 0x80000000; QEMU's -bios none -kernel jumps to the ELF entry in machine mode. */
ENTRY(_start)
MEMORY { RAM (rwx) : ORIGIN = 0x80000000, LENGTH = 16M }
SECTIONS {
    .text : { KEEP(*(.text.boot)) *(.text .text.*) } > RAM
    .rodata : { *(.rodata .rodata.*) *(.srodata .srodata.*) } > RAM
    .data : { __data_start = .; *(.data .data.*) *(.sdata .sdata.*) __data_end = .; } > RAM
    .bss (NOLOAD) : { __bss_start = .; *(.bss .bss.*) *(.sbss .sbss.*) *(COMMON) __bss_end = .; } > RAM
    . = ALIGN(16);
    . += 4096;
    __stack_top = .;
}
