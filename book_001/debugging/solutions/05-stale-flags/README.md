# Solution — 05-stale-flags  (SPOILER)

**Symptom:** score 9 should give `Modifier: 0` but the program prints `Modifier: +1`.

**Root cause:** a conditional jump reads the flags as they are *at that moment*. The program does `cmp eax, 13` (9 < 13, so the carry flag `CF` is set, meaning "below") but then runs `add dword [checks], 1` before `jae`. `add` sets all the arithmetic flags again from *its* result, clearing `CF`. `jae` ("jump if above or equal") tests `CF = 0`, so it jumps to `.high`.

In LLDB: before the `add`, `register read rflags` has bit 0 (`CF`) set; after the `si` over the `add`, bit 0 is clear. (GDB: `info registers eflags` before and after `stepi`.)

**Fix:** keep the `jae` immediately after its `cmp`, and do the counting before the `cmp` or after the jump (`mov` does not change flags, but `add`, `sub`, `inc`, `and`, `or`, `xor` and many others do).

**Lesson:** a `cmp` and the jump that uses it are one unit. Put nothing that touches flags between them.
