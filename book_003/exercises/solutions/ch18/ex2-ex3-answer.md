# Exercises 2 and 3 — a write fault; stepping over an instruction

`ex23_kernel.zig` (scenarios `pfw` and `div0skip`; build with `zig build -Dkernel=../../exercises/solutions/ch18/ex23_kernel.zig --prefix out/ex23`).

**2.** A *write* to `0x40000000` gives `page fault error=2 cr2=40000000: page not present, write, supervisor mode`. The error code is 2: bit 1
(W/R) is set, bit 0 (P) is clear (the page is not present), bit 2 (U/S) is clear (supervisor). The handler prints the three
bits as words.

**3.** `onDivide` adds 2 to the saved `rip` (`divl %ecx` is the two bytes `f7 f1`) and returns; the program continues with the *old*
`eax`, because a faulting `div` writes no result: `survived the divide error: eax=1`. Stepping over a faulting instruction is a
legitimate technique for an instruction you know the length of (the signal handlers of operating systems do it for emulation); it is
wrong as a general repair, because the length is only known for this one instruction. `check_ch18.py` builds and runs both.
