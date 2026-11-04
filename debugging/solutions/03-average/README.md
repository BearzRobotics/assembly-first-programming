# Solution — 03-average  (SPOILER)

**Symptom:** the program exits with 22, not 150.

**Root cause:** `al` is only 8 bits wide, so it holds 0–255. `200 + 100 = 300` does not fit; the CPU keeps the low 8 bits (300 − 256 = 44) and sets the **carry flag** to record that a bit was lost. Halving 44 gives 22. In GDB, `stepi` past the `add` and `info registers eflags` shows `CF` set, and `p $al` shows 44.

**Fix:** do the arithmetic in a wider register (`eax`, 32 bits) so the sum fits, as in `fixed.asm`.

**Lesson:** there is no error message. The CPU silently wraps around, and the carry flag is the only evidence. Chapter 5 uses that flag to detect overflow.
