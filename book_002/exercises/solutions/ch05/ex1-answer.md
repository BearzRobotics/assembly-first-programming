# Chapter 5, exercise 1: types from instructions

From the `-O0` disassembly of `widths` (`./show.sh out/cdemo_o0 widths`):

| Parameter | Register | Evidence | Type |
|---|---|---|---|
| 1 | `edi` (stored as `BYTE PTR [rbp-0x4]`) | `movsx edx,BYTE PTR [rbp-0x4]` | 1 byte, **signed** (`signed char`) |
| 2 | `esi` (`BYTE PTR [rbp-0x8]`) | `movzx eax,BYTE PTR [rbp-0x8]` | 1 byte, **unsigned** |
| 3 | `edx` (`WORD PTR [rbp-0xc]`) | `movsx eax,WORD PTR [rbp-0xc]` | 2 bytes, signed (`short`) |
| 4 | `ecx` (`DWORD PTR [rbp-0x10]`) | `shr eax,1` | 4 bytes, **unsigned** (a logical shift) |
| 5 | `r8` (`QWORD PTR [rbp-0x18]`) | stored whole, but added with `add eax,edx` | 8 bytes stored, **only 32 bits used** |

Ghidra's signature `int widths(char param_1,byte param_2,short param_3,uint param_4,int param_5)` gets the first four exactly (it also uses `char` for `signed char`). It gets the fifth *wrong against the source* (`long`) and *right against the machine code*: only the low 32 bits of `r8` influence the result. With `int l` in the source, the machine code is the same, and so is the decompiler's output; `check_ch05.py` builds that variant and confirms `int param_5`.

**Lesson:** a signature recovered from machine code describes what the function *uses*, not what its author declared.
