# Chapter 5, independent challenge: `out/mystery`

`main` (reachable from the entry point: the first argument of `__libc_start_main`; Chapter 4) makes three calls, each followed by a `printf`. The functions are at `0x401140`, `0x401180` and `0x4011bf` in the stripped program. The decompiler's output, and the C it corresponds to:

1. **`0x401140`** `ulong f(byte *p, long n)`: returns `0x1505` if `n == 0`; otherwise `h = 0x1505; do { h = h * 0x21 ^ *p++; } while (p != end);`. `0x1505` is 5381 and `0x21` is 33: the **djb2 hash with xor** over a byte string.
   ```c
   unsigned long hash(const uint8_t *p, unsigned long n) { unsigned long h = 5381; for (unsigned long i = 0; i < n; i++) h = (h * 33) ^ p[i]; return h; }
   ```
2. **`0x401180`** `long f(int *param_1)`: the first two `int`s are multiplied (`*param_1 * param_1[1]`: a width times a height), the 8-byte value at offset 8 is a **pointer to bytes** (`*(byte **)(param_1 + 2)`: `param_1 + 2` on an `int *` is 8 bytes), the bytes are summed and divided by the count: the **mean of a w by h image**. The structure is `{ int32_t w; int32_t h; const uint8_t *px; }`.
3. **`0x4011bf`** `ulong f(int a, int b)`: add as 64-bit, `255` if above 255, `0` if negative, else the sum: **a saturating add** into 0..255 (the decompiler says `ulong` for the result because `eax` was written and `rax` may be read).

`check_ch05.py` runs the program and compares its three lines with these models (`229395565455909` for `"reverse"`, `25`, and `255 0 120`).
