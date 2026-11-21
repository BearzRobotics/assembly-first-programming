# Chapter 22, exercise 6 — check the reader

For all six files (`greeter.exe`, `clicker.exe`, `host.exe`, `plugin.dll`, `helper.dll`, `badge.exe`) `pe.py imports` and `llvm-readobj --coff-imports` list the same DLLs with the same number of functions (`check_ch22.py` compares them): for `clicker.exe` three DLLs (KERNEL32 17, msvcrt 27, USER32 19), 63 functions in all.

What differs: `llvm-readobj` prints for each function its **hint** (an index into the DLL's name table that the loader tries first) and the IAT address, and it understands bound and delay-load imports (`--coff-imports` prints delay-load tables separately); `pe.py` prints names only, and only the ordinary table (none of these programs has a delay-load table). `pe.py` marks an import by ordinal as `#N`; `llvm-readobj` prints `Ordinal`. Neither of them tells you which imports the code actually calls.
