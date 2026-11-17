# Chapter 3, exercise 3: three unnamed files

| File | What it is | The line that made me sure |
|---|---|---|
| `mystery_a` | a **shared library** (a copy of `libgreet.so`) | `kind: shared library` and `linking: dynamic, no interpreter (needs nothing)`: type `DYN` without the `DF_1_PIE` flag, and no `INTERP` |
| `mystery_b` | a **stripped PIE program** (a copy of `hello_stripped`) | `kind: PIE executable` with `symbols: stripped (no .symtab)`: type `DYN` with `DF_1_PIE`, an interpreter, and no symbol table |
| `mystery_c` | a **Windows console program** (a copy of `hello.exe`) | `format: PE32+ (executable)`, `subsystem: Windows console`, `imports: kernel32.dll`: it is not an ELF file at all |
