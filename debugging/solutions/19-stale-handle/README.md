# Solution — 19-stale-handle  (SPOILER)

**Symptom:** no crash and no error. The program buries Brannoc and Isolde (handles `0:1` and `1:1`), clears the graveyard, buries Pip, and then undoes with the two old handles:

```text
buried Brannoc as 0:1
buried Isolde as 1:1
graveyard cleared
buried Pip as 0:1
undo 0:1 -> Pip          <- wrong: the entry that handle named was cleared
undo 1:1 -> stale        <- right
```

Asked to undo *Brannoc*'s burial, the program restores **Pip**. Nothing in the output says anything is wrong, which is what makes it dangerous: a stale handle that is accepted reads (or, with `gy_free`, *frees*) somebody else's object.

**The clue is in the handles.** Look at the line `buried Pip as 0:1`. Pip was put in slot 0 *after* the clear, and its handle is **identical** to Brannoc's, `0:1`. A handle is only worth anything if the generation changes every time its slot is freed. Two different objects that were given the same handle in the same run means the generation did not change.

**How to see it:** stop at `undo` and look at the generation array and the `used` flags (LLDB: `breakpoint set -n undo`, `run`, `memory read -f d -s 4 -c 4 &gens`, `memory read -f u -s 1 -c 4 &used`; GDB: `x/4dw &gens`, `x/4db &used`):

```text
broken:  gens = 0 0 0 0        used = 1 0 0 0      <- slot 0 holds Pip, and its generation is still 0
fixed:   gens = 1 1 0 0        used = 1 0 0 0      <- slots 0 and 1 were freed once each, so both went up
```

(The handle prints `stored + 1`, so a stored 0 is generation 1: the same number Brannoc's handle carried.)

**Root cause:** freeing a slot is two actions: *mark it unused* and *raise its generation*. `gy_free` does both. `gy_clear_all`, which frees every slot in one go, does only the first: the loop sets `used[i] = 0` and never touches `gens`. So after the clear every slot is free (correct) but every old handle still carries the slot's current generation. When Pip is put in slot 0, the old handle `0:1` is valid again, because the slot is in use and the generations match.

Why `1:1` was handled correctly: slot 1 is still unused after the clear, and `gy_get` checks `used` first. The check that saves you by accident is not the one you are counting on; put Pip in slot 1 instead and that handle would be accepted too.

**Fix:** give the bulk operation the same bump (`fixed.asm`): for every slot that is in use, clear `used` *and* `inc dword ptr [gens + rcx*4]`. Better, make `gy_clear_all` call the same code that frees one slot, so there is one place that says what "free" means.

**Lesson:** an invariant ("every free raises the generation") has to hold on **every** path that frees. The library's `pool_free` is the only way to free a slot of a `pool`, which is why `lib/pool.inc` cannot have this bug: it has no bulk-free that bypasses it, and a bulk free would be a loop that calls `pool_free`. This is the same lesson as Chapter 16's `16-column-out-of-step` (every operation must update all the columns) and Chapter 14's stale pointer, one level up: *a handle protects you from a stale object only if freeing always invalidates it.* Chapter 19's `make test` has a control for exactly this: a copy of the pool whose `pool_free` does not raise the generation (`ctl_pool_nobump`), which the random tests catch.
