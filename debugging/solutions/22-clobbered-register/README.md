# Solution — 22-clobbered-register  (SPOILER)

**Symptom:** the boot sector runs and echoes what you type, but every score gets the answer `Modifier: -1`, and scores like `2` are accepted instead of being refused.

**Diagnosis:** there is no `strace` here, and no operating system to ask. Reason from the two facts: (1) the answer never depends on the input, so the number that the comparisons use is not the number typed; (2) the answer is always "3 to 8", the bucket that contains **7**. Look for a 7: the BIOS calls `print` and `put_char` set `bx = 0x0007` (page 0, light grey) before `int 0x10`. The comment above `print` says it right: *Changes: ax, bx, si*.

Now look at who needs `bx`. `read_number` keeps its running total **in `bx`**, and calls `put_char` to echo each digit, which sets `bx` to 7. Then `main` keeps the finished number in `bx` and calls `print` for the line break, which sets `bx` to 7 again. Two bugs of one kind: the *caller* keeps a value in a register that the *callee* is documented to change.

The experiment that confirms it is the fix itself (below): after `print` and `put_char` save and restore `bx`, the same keystrokes give the right answers. (A debugger would also do it: QEMU can wait for a debugger with `-s -S`. I did not use one here, because the reasoning above was shorter than setting it up.)

**Root cause:** a register-use contract that was kept in one place (the comment) and broken in another (the callers). In 16-bit real mode there are only a few general registers, so it is tempting to keep values in the same few; the convention of Chapter 9 (callee-saved registers) is what makes that safe.

**Fix:** make `print` and `put_char` save and restore `bx` (`push bx` ... `pop bx`), so their contract becomes *Changes: ax, si* and the callers' `bx` survives (`solutions/22-clobbered-register/boot_modifier.asm`). The other fix is for the caller to keep the number somewhere the callee will not touch (another register, or memory). The first is better: one fix, in one place, covers every caller, present and future.

**Lesson:** the bug appeared in a program of 150 bytes and cost the same effort as a bug in a large one, because the *shape* is the same. Document what each routine changes, and when the routine is called from several places, make it preserve what it can. I made the same mistake a second time while writing the chapter's programs: in `segments.asm`, `print_hex16` changed `cx`, which the program was using to hold a value, and it printed `000B0000` where `000B8000` was expected.
