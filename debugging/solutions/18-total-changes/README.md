# Solution — 18-total-changes  (SPOILER)

**Symptom:** the program prints `total before reset: 30` and then `total after reset:  0`. Nothing in the program is supposed to touch `total` between the two lines; `clear_limits` is only supposed to zero the three limits. No error, no crash: a variable changed "by itself".

**Root cause:** `clear_limits` loops while `ecx <= 3` (`cmp ecx, 3` then `jbe`), so it runs for `ecx` = 0, 1, 2, **and 3**. There are only three limits, with valid indexes 0 to 2. The fourth store goes to `limits + 3*4`, which is the next thing in memory: `total` is declared right after `limits`, and the assembler places data in the order it is written, with no gap. The extra store zeroes `total`. This is Chapter 7's "index past the end" with a quiet victim: the hardware does not check array bounds, and the bytes just beyond the array belong to something else.

**How to find it without guessing:** `total` changes, so ask the debugger who changes it. A **watchpoint** stops the program whenever a chosen address is written. In LLDB:

```text
(lldb) process launch --stop-at-entry
(lldb) watchpoint set expression -w write -s 4 -- &total
(lldb) c            (three times: the three legitimate changes, each stopping in add_score)
(lldb) c
Watchpoint 1 hit:
old value: 0x61746f740000001e
new value: 0x61746f7400000000
* thread #1, name = 'broken', stop reason = watchpoint 1
    frame #0: 0x0000000000401221 broken`clear_limits at broken.asm:47
   46  	    mov   dword ptr [rdx + rcx*4], 0
-> 47  	    inc   ecx
(lldb) p/d $ecx
(unsigned int) 3
```

Four stops: three in `add_score` (the values 10, 20, 30 in the low four bytes of the printed number; LLDB shows 8 bytes, and the upper four are whatever lies after `total`), and the fourth in **`clear_limits`**, where the low four bytes change from `0x1e` (30) to 0. Two details to read correctly:

- A watchpoint stops *after* the instruction that wrote, so the arrow points at the line **after** the culprit (here the `inc`); the writing instruction is the one just above it, `mov dword ptr [rdx + rcx*4], 0`.
- `p/d $ecx` is 3 at that moment. The loop was storing to `limits[3]`, and `limits[3]` is `total`. `x/4dw &limits` confirms it: the four words at `limits` are `0 0 0 0`, the fourth being `total`. (GDB: `watch *(int*)&total`, then `continue` until the stop in `clear_limits`, then `p $ecx`.)

**Fix:** the loop condition. `jb` ("jump if below") instead of `jbe`: repeat while `ecx < 3` (`fixed.asm`). Both versions are easy to write, and an off-by-one is exactly the bug Chapter 6 warned about; the difference is whether the *last valid index* is 2 or 3.

**Lesson:** when a value changes and you do not know why, **do not read the whole program: ask the machine.** A watchpoint turns "something wrote here" into "this instruction wrote here, with these registers". Corruption at a distance is also why data layout matters (Chapter 12): the variable next to an array is the first victim of an overrun, which is why an overrun that "does nothing" in one build can break another when a declaration moves.
