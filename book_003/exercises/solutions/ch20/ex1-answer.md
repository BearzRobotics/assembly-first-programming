# Exercise 1: where does everything live?

`llvm-size -A zig-out/bin/fw-rv64.elf` and `llvm-nm -S -n` (chapter 20, section 20.4) give, for the RISC-V firmware:

| variable | section | size | address (this build) |
|---|---|---|---|
| `fw_rv.counter` (initial value 41) | `.data` | 4 bytes | the first byte of `.data`: `__data_start` |
| `fw_rv.table` (16 words, zero) | `.bss` | 64 bytes (0x40) | `.bss` starts here: `__bss_start` |
| `fw_rv.pool_memory` (256 bytes, `undefined`) | `.bss` | 256 bytes (0x100) | right after `table` |
| the stack (4096 bytes) | **in no section** | 4096 | the range just below `__stack_top`, which the linker script places 4096 bytes after `__bss_end` |

So `.data` is 4 bytes and `.bss` is 64 + 256 = 320 bytes, which is what `llvm-size` prints. Only `.data` has contents in the file; `.bss` is a size, and the stack is not even that: it is an address range nobody declared, which is why a stack overflow here silently writes over whatever lies below it.

For the AVR firmware (`fw-avr.elf`): `.data` is **23 bytes**, the 10-byte `greeting` plus the 13-byte string literal of the closing message (the linker script puts `.rodata` into `.data`, because a plain load cannot read flash), and `.bss` is **1 byte** (`blinks`). Of the chip's 2,048 bytes of RAM, 24 are used before the stack; the same 23 bytes also occupy flash, where the startup loop copies them from.
