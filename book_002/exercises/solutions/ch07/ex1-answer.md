# Chapter 7, exercise 1 - the four mystery functions

| function | what the code says | the C |
|---|---|---|
| `m1` | `lea eax,[rdi+0xf]`; `test edi,edi`; `cmovns eax,edi`; `sar eax,0x4` (both compilers): a bias of 15 is added to *negative* numbers only, then an arithmetic shift right by 4 | `x / 16` (rounded toward zero, so that negative numbers are right: -1 / 16 is 0, not -1) |
| `m2` | `lea eax,[rdi+rdi*4]` is `5x`; `movzx eax,al` keeps the low byte | `(x * 5) & 0xff` |
| `m3` | `mov eax,edi`; `neg eax`; `cmovs eax,edi` (both compilers): take `-x`, but if that is negative (so `x` was positive) keep `x` | the absolute value; `INT_MIN` stays `INT_MIN` |
| `m4` | a test for zero (`test edi,edi` / `je`), then `lea eax,[rdi-0x1]`, `test eax,edi`, `sete al` | `x != 0 && (x & (x - 1)) == 0`: x is a power of two |

The solution file is [`ex1-mystery-solutions.c`](ex1-mystery-solutions.c). `check_ch07.py` compiles it with `mystery.c` and compares the two for all 4,294,967,296 inputs: no input differs.
