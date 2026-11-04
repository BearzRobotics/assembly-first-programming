# Solution — 05-stale-flags  (SPOILER)

**Symptom:** score 9 should give `Modifier: 0` but the program prints `Modifier: +1`.

**Root cause:** a conditional jump reads the flags as they are *at that moment*. The program does `cmp eax, 13` (9 < 13, so the carry flag `CF` is set, meaning "below") but then runs `add dword [checks], 1` before `jae`. `add` sets all the arithmetic flags again from *its* result, clearing `CF`. `jae` ("jump if above or equal") tests `CF = 0`, so it jumps to `.high`.

In GDB: before the `add`, `info registers eflags` shows `CF`; after the `stepi` over `add`, it does not.

**Fix:** keep the `jae` immediately after its `cmp`, and do the counting before the `cmp` or after the jump (`mov` does not change flags, but `add`, `sub`, `inc`, `and`, `or`, `xor` and many others do).

**Lesson:** a `cmp` and the jump that uses it are one unit. Put nothing that touches flags between them.
