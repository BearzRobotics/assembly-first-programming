# Chapter 6, exercise 5 - a seventh argument (Microsoft x64)

`call7` in [`ex5-call7.c`](ex5-call7.c), compiled by clang for `x86_64-pc-windows-msvc`:

- the first four arguments in `ecx`, `edx`, `r8d`, `r9d`;
- the fifth, sixth and seventh at `[rsp+0x20]`, `[rsp+0x28]`, `[rsp+0x30]`: above the 32 bytes of shadow space;
- the frame is `sub rsp,0x38` = 32 (shadow) + 24 (three stack arguments) + 8 (alignment: 56 is 8 mod 16, and the return address makes the stack 16-aligned at the call).

`check_ch06.py` assembles it and checks these.
