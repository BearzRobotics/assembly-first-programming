# Chapter 4, exercise 5: two syntaxes

| Intel | AT&T |
|---|---|
| `mov DWORD PTR [rbp-0x8],0x1` | `movl $0x1,-0x8(%rbp)` |
| `add DWORD PTR [rbp-0x4],eax` | `add %eax,-0x4(%rbp)` |
| `cmp eax,DWORD PTR [rbp-0x14]` | `cmp -0x14(%rbp),%eax` |

The operands are swapped (the Intel destination is the AT&T last operand), registers get `%` and constants `$`, and the memory operand is
`displacement(base)`. The size of the first is a suffix (`movl`) because a constant has no size of its own; the second and third do not
need one because a register fixes the size. `check_ch04.py` finds all three lines in `objdump -M att`.
