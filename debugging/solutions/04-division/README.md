# Solution — 04-division  (SPOILER)

**Symptom:** `Floating point exception` (SIGFPE), exit status 136, even though there is no floating-point code.

**Root cause:** the 32-bit `div ecx` divides the 64-bit value `edx:eax` (the two registers glued together, `edx` as the high half) by `ecx`. The program used `edx` as a scratch register for loading scores, so `edx` still held 11 when `div` ran. The dividend was therefore 11 × 2³² + 71, and the quotient is far too big to fit in 32 bits. The CPU raises a divide error, and Linux reports it as SIGFPE (the name is historical).

In LLDB: `run` stops with `stop reason = signal SIGFPE: integer divide by zero` and the arrow on the `div` line; `register read edx` shows 11 instead of 0. (GDB: `run`, `x/i $rip`, `p $edx`.)

**Fix:** put `xor edx, edx` immediately before `div` (as in `scores.asm`, Chapter 4), or avoid using `edx` as scratch.

**Lesson:** some instructions use registers *implicitly*. Always check the documentation for the instructions you use: Chapter 23 shows how.
