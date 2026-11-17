# Exercises 4 and 5

**4.** The timer divisor is `1193182 // hz`: 100 Hz -> 11931 (actual rate 1193182 / 11931 = 100.0069 Hz); 1000 Hz -> 1193 (1000.1526 Hz); 18 Hz ->
66287, which is **larger than 65535**: it does not fit the 16-bit divisor, so `startTimer(18)` would silently program a
different rate (`@intCast` panics in a safe build, which is the better failure; the PC's own default, 18.2 Hz, is the divisor value 0
meaning 65536).

**5.** `objdump -d` of the kernel finds the `sti` of `cpu.waitForInterrupt` followed directly by `hlt`. If another instruction were between
them, an interrupt arriving after `sti` and before `hlt` would run its handler (and increment `ticks`) first; the `hlt` that follows
would then sleep with nobody left to wake it, and the program would never see the fifth tick. `sti` delays interrupt recognition by one
instruction, so `sti; hlt` is atomic with respect to interrupts. `check_ch18.py` checks that every `sti` in the kernel is followed
by `hlt`.
