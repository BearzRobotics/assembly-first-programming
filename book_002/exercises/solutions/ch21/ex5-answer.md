# Chapter 21, exercise 5: two conventions

Windows (`conv-win.o`, `six`): arguments 1 to 4 in `rcx`, `rdx`, `r8`, `r9`; arguments 5 and 6 at `[rsp+0x28]` and `[rsp+0x30]` (the listing's `qword ptr [rsp + 0x28]`, `[rsp + 0x30]`), above the return address and the 32-byte shadow space. `sizeof(long)` is 4 (`mov eax, 0x4`). Linux (`conv-linux.o`): all six in `rdi`, `rsi`, `rdx`, `rcx`, `r8`, `r9`, no stack reads; `sizeof(long)` is 8.
