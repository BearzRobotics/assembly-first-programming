/* virt.ld - where the program lives on QEMU's "virt" machine. RAM starts at 0x80000000. QEMU's -kernel option reads this
   ELF file and puts each segment at the address the linker gave it, so this script is the program's memory map. */
OUTPUT_ARCH(riscv)
ENTRY(_start)
MEMORY
{
    ram (rwx) : ORIGIN = 0x80000000, LENGTH = 128M
}
SECTIONS
{
    .text   : { *(.text.start) *(.text .text.*) } > ram
    .rodata : { *(.rodata .rodata.*) } > ram
    .data   : { *(.data .data.*) } > ram
    .bss    : { __bss_start = .; *(.bss .bss.*) *(COMMON) __bss_end = .; } > ram
    . = ALIGN(16);
    . += 4096;                     /* a 4 KiB stack above the program */
    __stack_top = .;
}
