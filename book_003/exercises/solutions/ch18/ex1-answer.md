# Exercise 1 — read a gate from the debugger

`nm zig-out/bin/kernel | grep idt.table` gives the address of the table (a `b` symbol: it is in `.bss`; the loader's page tables
map it, and the kernel fills it in at run time). Vector 14's gate is at `table + 14 * 16`. In gdb, stopped at the first exception
(`hbreak isr.dispatch`), `x/2gx` prints it as two 64-bit words. The decoding (Intel SDM Figure 7-8):

| bits | field | value for vector 14 |
|---|---|---|
| 0..15 and 48..63 of word 0, all of word 1 (low 32) | handler address | the address of the stub of vector 14 |
| 16..31 | selector | `0x0008` (the kernel's code segment) |
| 32..34 | IST | 0 |
| 40..43 | type | `0xE` (interrupt gate) |
| 45..46 | DPL | 0 |
| 47 | present | 1 |

At that address: `push 0xe` then `jmp isr_common`. The stub of vector 0 starts with `push 0x0` and then `push 0x0`: a placeholder for the
error code the processor did not push, then the vector. Vector 14 pushes **only** its number, because the processor already pushed
a real error code (the page-fault bits). `check_ch18.py` decodes the two gates and disassembles the stubs.
