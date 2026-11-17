# Exercise 4 — refuse unsafe segments

`ex4_elfcheck.zig` defines `segmentOk(paddr, memsz)`: false below 1 MiB (everything the loader and BIOS use is there, including the
kernel *file* at 0x20000), false when `paddr + memsz` exceeds 1 GiB (the page tables map no more), and false when the addition
wraps around (`std.math.add` returns an error). Its three tests pass (`zig test ex4_elfcheck.zig`: "All 3 tests passed").
To use it in the loader, call it in the `PT_LOAD` loop before the `@memcpy` and `die("segment at {x} is not in the safe range", ...)`
when it returns false. The wrap-around case matters: `0xFFFF_FFFF_FFFF_F000 + 0x2000` is a small number in unsigned arithmetic,
and a check written as `paddr + memsz <= limit` would accept it.
