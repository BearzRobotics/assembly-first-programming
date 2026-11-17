# Exercise 3: a memory test in memory you may not use

`ex3.patch` moves the memory test to 0x90000 (a megabyte starting inside the legacy hole between 640 KiB and 1 MiB).  The kernel
asks `logic.usable_range` first, and refuses: it prints `bm: memtest range is not usable RAM` and exits with code 6, which makes
QEMU's own status 13 ((6 << 1) | 1).  `accept.py` rejects it because the transcript stops before the `memtest ... ok` line.

Without the check the kernel would have written over the BIOS data and the video memory, and then over the kernel's own image
(it starts at 1 MiB, inside the tested range).

```values
last_line = bm: memtest range is not usable RAM
qemu_status = 13
accepted = no
```
