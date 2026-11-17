# Exercise 6 — hand-written declarations

`ex6-ctypes.py LIB` declares `tab_stats` twice and calls the library with each declaration, with a guard word placed after the structure:

```console
$ python3 ex6-ctypes.py zig-out/v1_1/libtab.so.1
library 1.1.0
Stats32: entries 1, bytes 8, guard intact
Stats64: entries 34359738369, bytes 0, guard intact
$ python3 ex6-ctypes.py zig-out/v1_2/libtab.so.1
library 1.2.0
Stats32: entries 1, bytes 0, guard 0x8
Stats64: entries 1, bytes 8, guard intact
```

| declaration | library 1.1 (32-bit counters) | library 1.2 (64-bit counters) |
|---|---|---|
| two 32-bit fields | correct | **corrupts**: the library writes 16 bytes into an 8-byte structure; `bytes` reads 0 and the guard word is overwritten with 8 |
| two 64-bit fields | **misreads**: the two 32-bit counters land in one 64-bit field (`8 << 32 | 1 = 34359738369`) and `bytes` is whatever was there before | correct |

Only the declaration that matches the library is right, and ctypes cannot tell you which one that is. A *too small* declaration (the 32-bit one against 1.2) is the dangerous one: it is memory corruption. A *too big* one only misreads, because the library writes fewer bytes than the structure has room for.
