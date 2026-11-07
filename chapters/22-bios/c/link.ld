ENTRY(_start)
SECTIONS { . = 0x7C00; .text : { *(.text.start) *(.text*) *(.rodata*) } .signature 0x7DFE : { *(.signature) } }
