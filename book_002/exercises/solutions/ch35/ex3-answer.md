# Chapter 35, exercise 3 — recover the program's own functions (milestone M3)

`../../tools/ghidra.sh out/stockroom.exe functions` lists 163 functions (Ghidra 12.2). The entry point `0x140001420` (34 bytes) is `mainCRTStartup`; the first function after the C start-up stubs, `0x140001509`, 1984 bytes,
is the program's `main` (its decompilation contains the usage string and the command comparisons): found by following the entry point, or by asking which function uses the string `usage: stockroom ...`.
Two small helpers come before it: `0x140001480` (53 bytes, `strlen` + `WriteFile`: `put`) and `0x1400014b5` (84 bytes, formats into a 0x200-byte buffer and calls `put`: `putf`).
Everything else in the user code is inlined into `main`, which is why it is large (the compiler built with `-O1`). Rename them in Ghidra (`put`, `putf`, `main`). Claims C4, C5.
The decompiler shows `RegGetValueA((HKEY)0xffffffff80000001, ...)`: `0x80000001` is `HKEY_CURRENT_USER` (`winreg.h`), sign-extended.
