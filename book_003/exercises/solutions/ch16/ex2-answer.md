# Exercise 2 — the boot sector as the BIOS leaves it

`bootsector.gdb` sets `hbreak *0x7c00` and continues. At the stop: `rip = 0x7c00`, `cs = 0` (so segment `0000`, offset `7c00`: the famous
`0000:7C00`), `dl = 0x80` (the BIOS passes the **boot drive number** in `dl`: `0x80` is the first hard disk; this is why Chapter 17's stage 1
saves `dl` before anything else), and the eight bytes at `0x7c00` are the first eight bytes of the file `hello.bin`: `fa 31 c0 8e d8 8e d0 bc` (`cli; xor ax,ax; mov ds,ax; mov ss,ax; mov sp,...`). At `0x7dfe`: `55 aa`, the signature, the last two bytes of the 512-byte copy.
