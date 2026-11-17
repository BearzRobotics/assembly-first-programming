# Exercise 5 — the boot information from gdb

`ex5.gdb` stops at `kmain` (`hbreak kmain`) and prints:

- `p/x *info`: `magic = 0x544f4f424f464641` (the bytes `AFFOBOOT`), `version = 0x1`, `mmap_count = 0x7`, `mmap = 0x6010`,
  `cmdline = 0x7000`, `kernel_phys_start = 0x100000`, `kernel_phys_end = 0x103330`.
- `x/s info.cmdline`: `"scenario=hello"`.
- `x/3gx info.mmap`: the first MemEntry: `base = 0`, `length = 0x9fc00`, `kind = 1`.

The `info` pointer itself is `0xb320 = 0x8E00 + 9504` (9504 is the size of `loader.bin`): the first byte after the loader's code and data, where its
`.bss` starts. The `BootInfo` is a global variable of the loader, not memory the kernel allocated. The kernel must copy anything it wants to keep before it
reuses that memory. `check_ch17.py` runs the script.
