# Solution — 10-overflow  (SPOILER)

**Symptom:** with a short name the program prints `Level: 1`. With `Bartholomew` it prints `Level: 109`, though nothing in the program ever sets the level except its initial value.

**Root cause:** `name` is 8 bytes, but the program asks `read` for up to 64. `read` obeys the count you give it, not the size of your buffer. "Bartholomew" is 11 letters, so the 9th letter, `m` (ASCII 109), is written into the byte **after** the buffer, and that byte is `level`. In GDB, stop before printing and run `x/10xb &name`: the bytes `42 61 72 74 68 6f 6c 6f` fill `name`, and `level` (`0x402016`) already holds `0x6d`, the letter `m`. The 10th and 11th letters spill over too, into whatever follows.

**Why nothing complained:** the CPU and the kernel check *permissions* (can this program write here?), not *meaning*. The address belongs to the program's own `.data`, so the write is legal. This is a **buffer overflow**; in programs that handle input from others it is a security flaw as well as a bug.

**A debugging trap:** a GDB watchpoint did **not** stop when the byte changed. Two details matter (checked with GDB 17.1):

- In assembly, a label has no type, so `watch level` is rejected (`'level' has unknown type; cast it to its declared type`) and **no watchpoint is set at all**. You must give it a type: `watch *(unsigned char *)&level`.
- Even with a valid hardware watchpoint, the program ran to the end without stopping. As a control, the same kind of watchpoint on a variable changed by the program's *own* `mov` instruction fires immediately (`Old value = 1`, `New value = 9`). Here the write was done by the **kernel** inside the `read` system call, and a watchpoint only sees changes made by the program's own instructions.

LLDB behaves the same way (checked with LLDB 21.1.8): `watchpoint set expression -s 1 -w write -- (char*)&level` stops once, for the program's own earlier write to `level`, and never when `read` changes the byte; the program finishes by printing `Level: 109`.

So when a variable changes "by itself" and `watch` stays silent, look at the system calls (and library functions) that were handed a pointer to nearby memory, and inspect memory right after each.

**Fix:** never accept more bytes than the buffer holds. `read_line(buffer, capacity)` from Chapter 10 stores at most `capacity` bytes and discards the rest of the line. `fixed.asm` uses it: `Bartholomew` is cut to `Bartholo` and `Level` stays 1. (An alternative is `mov edx, 8` for the `read`, but then the unread letters stay in the input and are misread as the next command.)

**Lesson:** every buffer has a size, and every operation that fills it needs that size as an input. Chapter 7 said the hardware doesn't check array bounds; this is that lesson with input as the attacker.
