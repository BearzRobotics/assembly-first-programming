/* link.ld - the memory layout of an ATmega328P for ld.lld.
   Flash starts at address 0 (the reset vector). The SRAM is in the DATA address space, which ELF files for AVR
   place at 0x800000, so the first SRAM byte (data address 0x0100) is 0x800100. */
SECTIONS {
  . = 0;
  .text : { *(.text*) }
  . = 0x800100;
  .bss : { *(.bss*) }
}
