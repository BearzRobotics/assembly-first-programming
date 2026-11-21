# Chapter 12, exercise 2 - which layout?

`FUN_00401180` (array of records) and `FUN_004011c9` (two columns) compute the same sum.

- `FUN_00401180`: one pointer `rax` advances by `add rax, 0x20`, and the end is `base + n*32` (`shl rsi, 5`). The two fields it reads are `WORD PTR [rax+6]` and `QWORD PTR [rax+0x18]`. **The element size is 32 bytes.**
- `FUN_004011c9`: one index `rax` advances by `add rax, 1`; the reads are `WORD PTR [rsi+rax*2]` and `QWORD PTR [rdi+rax*8]`. **The element sizes are 2 and 8 bytes**, in two separate arrays.

For `n` = 1,000,000: the column version reads `1,000,000 x (2 + 8)` = **10 MB** and every byte it loads is used. The record version walks 32 MB: it touches only 10 of every 32 bytes, but memory is fetched in 64-byte cache lines, so **all 32 MB** are read (Book 1, Chapter 16). The record version moves 3.2 times as much data for the same answer.
