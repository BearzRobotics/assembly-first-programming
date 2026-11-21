# Chapter 23, exercise 1 — fill in the table

(clang 21.1.8, `-O1`, from `make`; Windows build cross-built with the `x86_64-w64-mingw32` target.)

| | `out/linux/wcount-clang` | `out/windows/wcount-clang.exe` |
|---|---|---|
| File size | 16,552 bytes | 240,128 bytes (the MinGW runtime is linked statically) |
| Entry point | `0x10b0` (`_start`, an address relative to the load base: it is a PIE) | RVA `0x1420` (`mainCRTStartup`), image base `0x140000000` |
| Base | random at each run (PIE) | preferred `0x140000000`, relocatable (`.reloc`) |
| Sections | 31 section headers (`readelf -h`), 4 `LOAD` segments | 16 sections |
| Code section | `.text` | `.text` |
| Strings | `.rodata` | `.rdata` |
| Libraries imported | `libc.so.6` (`NEEDED`) | `KERNEL32.dll` (16 functions), `msvcrt.dll` (35) |
| Imported functions | 13 (`nm -D --undefined-only`: includes weak start-up hooks and `stderr`) | 51 |

`check_ch23.py` recomputes each cell from the files.
