# Chapter 14, exercise 4: a parser check

`python3 ex4-compare-phdrs.py ../../../chapters/14-elf-internals/out/curl ../../../chapters/14-elf-internals/out/libgreet.so` prints:

    curl: 14 program headers, 4 LOAD, flags ['R', 'R E', 'R', 'RW'], same as readelf: True
    libgreet.so: 11 program headers, 4 LOAD, flags ['R', 'R E', 'R', 'RW'], same as readelf: True

Both have the four-`LOAD` layout (headers and dynamic tables; code; read-only data; data and `.bss`), which is what a current GNU linker produces with `-z separate-code` (the default): code and constants are in separate pages, so the code page is never readable data and the constants are never executable. (An older linker produced two `LOAD` segments, `R E` and `RW`.) The only difference between the two files is the number of non-`LOAD` headers (curl is a PIE and has `INTERP`, `PHDR` and more notes).
