# Solution — 20-subtract-compare  (SPOILER)

**Symptom:** no crash, no error, a list that is *almost* sorted. The output of `./broken` is two sorted runs, one after the other:

```text
Alder  xp 2200000000
Zenobar  xp 2500000000
Isolde  xp 3000000000
Cedric  xp 4294967295
Mara  xp 0
Pip  xp 50
Brannoc  xp 100
Bree  xp 70000
```

The characters with xp above 2^31 (2147483648) come first, in order, and then the ones below it, in order. The merge sort itself is fine (each run is sorted, and the whole result is a permutation of the characters); it is being told the wrong answer for some pairs.

**How to find it:** stop in the comparison callback and look at its first call (GDB: `break cmp_xp`, `run`, `info registers rsi rdx`, `x/8uw &xp`, `finish`, `p (int)$eax`; LLDB: `breakpoint set -n cmp_xp`, `register read rsi rdx`, `memory read -f u -s 4 -c 8 &xp`, `thread step-out`, `register read eax`). The first call has `esi = 0` and `edx = 1`: it compares character 0 (xp 100) with character 1 (xp 3000000000). The callback must return a **negative** number (character 0 sorts before character 1). It returns `1294967396`, which is positive: the sort believes 100 is *larger* than 3000000000.

**Root cause:** the callback subtracts: `eax = xp[i] - xp[j]`. For small numbers the sign of the difference is the order. But the subtraction is done in 32 bits, and `100 - 3000000000` is `-2999999900`, which does not fit in a **signed** 32-bit number (the callback's result is read as a signed `int`): modulo 2^32 it wraps around to `+1294967396`. The difference of two unsigned numbers is only safe to read as a signed number if the two numbers are less than 2^31 apart. These xp values are up to 2^32 − 1, so some pairs are 2^31 or more apart and get the wrong sign. Pairs on the same side of 2^31 are always fine, which is why each of the two runs is sorted and why a test with small numbers never finds the bug.

**Fix** (`fixed.asm`): compare, do not subtract. `cmp` sets the *carry* flag when the first number is below the second (unsigned), and `seta` sets `al` when it is above:

```asm
    mov   ecx, [rdi + rsi*4]
    xor   eax, eax
    cmp   ecx, [rdi + rdx*4]
    seta  al                        # 1 if xp[i] > xp[j]
    sbb   eax, 0                    # minus 1 if xp[i] < xp[j]
    ret
```

This is the library's `cmp_col_u32`. (The library's `cmp_col_u8` and `cmp_col_u16` *do* subtract, and that is safe: a byte or a 16-bit number is zero-extended into 32 bits first, so the difference always fits.)

**Lesson:** a comparison function must return the *sign* of the comparison, and `a - b` is only the sign when the subtraction cannot overflow. The same bug is famous in other languages: C's `qsort` comparators that return `a - b` for `int` values fail the same way. Test a comparison with values at the **ends** of the range (0, 1, 2^31 − 1, 2^31, 2^32 − 1), and check the sorted result with an independent test: `check_ordered` that walks the output and asserts `xp[idx[k]] <= xp[idx[k+1]]` would have failed on the first run.
