# Solution — 11-no-seed  (SPOILER)

**Symptom:** the program never prints anything and never exits (`timeout 2 ./broken` is killed: exit status 124). There is no error message.

**Root cause:** the generator's state (`rng_state`, in `.bss`) starts as **0** because nothing seeded it. The xorshift step is only shifts and exclusive-ORs, and `0` stays `0` under all of them: the state never changes, and every call to `rng_next32` returns 0. Meanwhile `rng_uniform` uses *rejection sampling*: it throws away any draw below a threshold (here `2^32 mod 6 = 4`) and draws again. A generator stuck at 0 is always below 4, so it is always rejected, forever.

In LLDB:
- `x/gx &rng_state` shows `0x0000000000000000`.
- `breakpoint set -n rng_next32 -K false`, `run`, `thread step-out`, and `p/d $eax` shows `0`. (GDB: break on `rng_next32`, `finish`, `p $eax`.)
- `p $r12d` (the threshold) shows `4`: so `0 < 4`, rejected, every time.

**Fix:** seed the generator before the first roll: `call rng_seed_system` (random every run) or `call rng_seed` with a number (repeatable). `fixed.asm` does the first and prints a different roll each run.

**Design lesson:** two sensible choices combined into a hang. Each was fine alone: xorshift needs a nonzero state, and rejection sampling needs a generator that can produce values above the threshold. Library code can defend against this. `rng_seed` and `rng_seed_system` both force a zero state to 1, but they cannot protect a program that never calls them. A more defensive `rng_next32` could check for a zero state and seed itself; a loop that retries a random draw should also have a retry limit (as the Intel manual recommends for `rdrand`) so it fails with an error instead of hanging.
