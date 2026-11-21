# Chapter 26, exercise 1: three nameless files

| File | Architecture | Evidence |
|---|---|---|
| `unknown-1.bin` | ARM Cortex-M, Thumb-2, little endian | word 0 is `0x20005000` (end of a RAM region at `0x2000_0000`), word 1 `0x08000037` and words 2, 3 `0x0800008f` are odd addresses in flash at `0x0800_0000`: a vector table (initial SP, reset handler, two faults); the odd low bit is the Thumb flag. |
| `unknown-2.bin` | RISC-V (RV64, standard 32-bit encoding) | no table; every four-byte word ends in the bits `11`; the first word `37 11 00 01` has opcode `0x37` (`lui`); disassembled as `riscv64` (`./rawdis.sh riscv64 out/unknown-2.bin 0x80000000 +m`) it sets a stack pointer and then has a function prologue (`addi sp, sp, -0x70`, `sd ra, ...`). The same bytes as AVR (`avr-objdump -D -b binary -m avr:5`) give random instructions. |
| `unknown-3.bin` | AVR (8 bit) | `0c 94 xx 00` repeated every 4 bytes: `jmp` instructions, an interrupt vector table at address 0 (the first one is reset); `file` even says "AVR firmware, reset at 0x004c". |

Not enough: `binwalk -Y` named all three Thumb (and one as big endian), so it is not evidence here.
Verified by `check_ch26.py`.
