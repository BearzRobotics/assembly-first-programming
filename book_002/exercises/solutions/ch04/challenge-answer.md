# Chapter 4, independent challenge: `out/mystery`

| Case | What it does | The evidence in the disassembly | The source |
|---|---|---|---|
| `a` | the number of **1 bits** of its argument (255 -> 8) | a loop with `lea eax,[rdi-0x1]` and `and edi,eax`: `x & (x - 1)` clears the lowest set bit; an `add edx,1` counts the passes; the loop ends when `x` is zero | `while (x) { x &= x - 1; n++; }` |
| `b` | the **greatest common divisor** (48, 18 -> 6) | `cdq` then `idiv esi` (a signed division, the remainder is in `edx`); `esi` takes the remainder and `ecx` the old divisor; the loop ends when the remainder is zero | Euclid: `t = a % b; a = b; b = t;` |
| `c` | a **hash of a string**: `h = h * 31 + byte`, starting from 7 ("abc" -> 304891) | `mov eax,0x7`, then `shl ecx,5; sub ecx,eax` (that is `h * 32 - h` = `h * 31`), `movzx eax,BYTE PTR [rdx]` and an add; the loop walks `rdx` up to `rdi + n` | `for (i = 0; i < n; i++) h = h * 31 + s[i];` |
| `d` | the **absolute value, limited to 100** (-250 -> 100) | `neg eax; cmovs eax,edi` (the absolute value without a branch), then `cmp eax,0x64; cmovg eax,edx` with 100 in `edx` | `if (x < 0) x = -x; if (x > 100) x = 100;` |

How I was sure: the four example outputs fit, and `check_ch04.py` runs the binary against a Python model of each function on 40 random inputs.
What I could not tell from the code alone: the names; that `f_a` is *unsigned* (the loop's test is `jne`, which does not say); the **type** of `f_c`'s
parameter (it reads a byte and zero-extends it with `movzx`: that makes it `unsigned char`, and the hash's result unsigned because of the multiplier trick, but a
signed variant would differ only in later use); and whether `f_d`'s clamp was written as two `if`s or as `min` and `abs`.
