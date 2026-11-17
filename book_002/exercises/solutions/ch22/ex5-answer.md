# Chapter 22, exercise 5 — compiler or platform?

`python3 compare.py count_text` (instruction counts): clang Linux 37, gcc Linux 45, clang Windows 42, gcc Windows 46.

**Same platform, different compiler (compiler's choices):**
- clang compiles the `switch`-like character test to a **jump table** (`jmp rbx` on Linux, `jmp r14` on Windows: an indirect jump); gcc uses a **bit test** (`bt rbx, r8` against the mask `0x800013`) and no table, on both platforms.
- gcc's Linux build begins with `endbr64` (Ubuntu's gcc enables `-fcf-protection` by default); no other build does: that is the compiler's/distribution's default flag, not the platform (the MinGW gcc does not add it).
- gcc zeroes the counters with two separate stores, clang with one (`movups` on Linux).

**Same compiler, different platform (platform's choices):**
- argument registers (`rdi`, `rsi`, `rdx` against `rcx`, `rdx`, `r8`);
- the 32-bit `long` (`inc dword ptr [r8]` against `inc qword ptr [rdx]`), which changes the layout of `struct stats` (the offsets of `words`, `bytes` and `sum`);
- extra callee-saved pushes of `rsi` and `rdi` in the Windows function.

How I know: the FNV constants and the algorithm are the same in all four builds (`imul` by `0x1000193`, start value `0x811c9dc5`), so the differences are in the code *around* them, and comparing the same compiler on the two platforms isolates the platform. The check script verifies each statement above on the four binaries.
