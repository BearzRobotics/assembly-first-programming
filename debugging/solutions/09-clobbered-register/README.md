# Solution — 09-clobbered-register  (SPOILER)

**Symptom:** "tick" prints once, not three times, and there is no error.

**Root cause:** `main` keeps its tick counter in `rbx`. `rbx` is a **callee-saved** register in the System V AMD64 ABI: a function that uses it must restore it before returning, so the caller can rely on it surviving a call. `say_tick` uses `ebx` as scratch (`mov ebx, tick_len`, so `ebx` = 5) and never restores it. After the call, `main` does `inc ebx` and gets 6, and `cmp ebx, 3` / `jb` sees "not below 3", so the loop ends after one pass.

In LLDB: `breakpoint set -n start_again -K false` (the loop label has no `.L` prefix in this program, so the debugger can see it), `run`, `p/d $ebx` (0), then `thread step-over` twice, past the `call`, and `p/d $ebx` again: 5, not 0. (GDB: `break start_again`, `run`, `p $ebx`, `next`.)

**Fix (either):**
- Use a **caller-saved** register as scratch in `say_tick` (`rcx`, `rdx`, `rsi`, `rdi`, `r8`–`r11`), or no scratch at all (`mov edx, tick_len`). That is what `fixed.asm` does.
- If `say_tick` really needs `rbx`, `push rbx` at the start and `pop rbx` before `ret`.

**Lesson:** the calling convention is a contract. The caller may trust `rbx`, `rbp`, `r12`–`r15` across a call, and the callee may freely change the others. Break the contract and bugs appear far from the cause. (This one is silent; in C it surfaces as a function that "works alone but breaks its caller".)
