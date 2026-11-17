# Exercise 1 — the reset vector

Started with `-S` (frozen), the machine's first state is `rip = 0xfff0`, `cs = 0xf000` (gdb: `info registers rip cs`). The code segment's
*base* is not `0xf0000` as real-mode arithmetic would suggest but `0xffff0000`, a hidden part of the register that the processor
sets at reset (Intel SDM Table 12-1: "CS Selector = F000H, Base = FFFF0000H", "EIP 0000FFF0H"), so the first instruction is fetched from the
linear address `0xffff0000 + 0xfff0 = 0xfffffff0`, 16 bytes below the top of 4 GiB. `x/5xb 0xfffffff0` shows the bytes there:
`ea 5b e0 00 f0`, which `objdump -D -b binary -m i8086 -M intel` decodes as `jmp 0xf000:0xe05b`. A far jump reloads `CS` with the
selector `0xf000`, whose base is now `0xf0000`, so the next instruction is at `0xf0000 + 0xe05b = 0xfe05b`: inside the BIOS image that QEMU maps below
4 GiB and just below 1 MiB (`0xf0000..0xfffff`). The sixteen bytes are just enough for one jump, which is why the manual calls them the "reset vector".
