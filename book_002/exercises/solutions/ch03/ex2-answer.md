# Chapter 3, exercise 2: size is not content

`hello_pie` has an `INTERP` program header and a `DYNAMIC` segment: it is **dynamically linked** and needs `libc.so.6`
(`readelf -d`), so the C library's code is not in the file. `hello_static` has neither (`identify.py` says `static (no
interpreter, no dynamic section)`): the part of the C library the program uses (the output code behind `puts`, the start-up
code, locale and memory-allocation support) is copied into the file. The program headers show it without disassembling anything:
`hello_pie` has 14 program headers and 31 sections and is 15,952 bytes, `hello_static` has 11 program headers and 28 sections
and is 816,880 bytes: 816,880 // 15,952 = 51.
