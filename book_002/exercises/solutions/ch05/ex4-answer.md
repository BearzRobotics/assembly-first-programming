# Chapter 5, exercise 4 - the structure from the evidence

| offset | evidence | field |
|---|---|---|
| 0 | `find_account`: `*piVar2 == param_1`, the first dword of each element is compared with the argument | `uint id` |
| 4 | `apply_fee`: `*(int *)(param_1 + 4)` is read, multiplied by the percentage and written back | `int balance` |
| 8 | `*(byte *)(param_1 + 8) & 1` is tested | flags (a bit set); the code reads one byte, so the width is a guess |
| 10 | `main` passes `lVar4 + 10` to the checksum function and to `printf("%s")` | `char name[12]` (the size up to the next 4-byte boundary after 22) |
| size | `find_account` steps `piVar2 + 6`: six dwords | 24 bytes |

The compiler's own layout (`./offsets`): `sizeof = 24`, `id` at 0 (4), `balance` at 4 (4), `flags` at 8 (2), `name` at 10 (12). `check_ch05.py` runs Ghidra's `ReStruct` with these fields and compares the offsets and sizes with `offsets`: they are equal. The only thing the code could not tell us is that `flags` is two bytes wide, and `name` has 12 bytes (the loop in `checksum` reads until a zero byte, and never says where the array ends: the 2 bytes of padding are invisible too).
