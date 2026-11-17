# Chapter 12, exercise 3 - the table machine

`x/15db 0x402180` gives `1 4 4 4 4 | 1 2 4 4 4 | 4 4 2 3 4`: five columns per row (the code indexes `[rax+rax*4+0x402180]`), one row per state. The character classes, from the code that computes the column: 0 a lower-case letter (`lea ecx,[rdx-0x61]; cmp cl,0x19`), 1 `=` (`cmp dl,0x3d`), 2 a digit (`lea ecx,[rdx-0x30]; cmp cl,9`), 3 `;` (`cmp dl,0x3b`), 4 anything else.

| state \ class | letter | `=` | digit | `;` | other |
|---|---|---|---|---|---|
| 0 (start) | 1 | 4 | 4 | 4 | 4 |
| 1 (key) | 1 | 2 | 4 | 4 | 4 |
| 2 (value) | 4 | 4 | 2 | 3 | 4 |

The loop stops when the state is above 2 (`cmp eax, 2; jg`): 3 is done, 4 is bad. Trace of `"a=1;"`: start 0; `a` (letter) -> 1; `=` -> 2; `1` (digit) -> 2, and the digit counter goes to 1 (the code adds to `*digits` when the new state is 2 and the class was a digit); `;` -> 3; the end. The function returns 3 and the digit count is 1. Check: `p ((int (*)(char *, int *))0x4013d2)("a=1;", $buf)` in gdb gives 3 and `*$buf` is 1. `check_ch12.py` compares the table with the program and a model of the machine.
