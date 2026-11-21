# Chapter 10, documentation exercise - how many hardware watchpoints?

- **Intel SDM, volume 3 (System Programming Guide), the chapter on debug and performance monitoring:** the processor has **four** debug address registers, `DR0` to `DR3`; each holds one linear address and, through `DR7`, a length (1, 2, 4 or 8 bytes) and a condition (execute, write, read or write). So **four** hardware watchpoints (or breakpoints, they share the registers) at a time.
- **gdb manual, section Setting Watchpoints:** gdb uses the hardware when it can (`show can-use-hw-watchpoints` is 1 by default) and says it cannot insert more than the hardware holds.
- **The experiment** (`doc-watchpoints.gdb`): stop in `main`, set five access watchpoints on five addresses, `continue`. The first four are fine. gdb numbers them from 2 (breakpoint 1 is the one in `main`), so the fifth is number 6, and the program refuses to run:

```text
Warning:
Could not insert hardware watchpoint 6.
Could not insert hardware breakpoints:
You may have requested too many hardware breakpoints/watchpoints.
```

A `watch` (not `awatch`) on a *register-dependent* expression would silently become a **software** watchpoint (gdb single-steps and compares): thousands of times slower. `awatch` and `rwatch` refuse instead, with the message `Expression cannot be implemented with read/access watchpoint`, which is also why `watchlog.py` evaluates the address first with `eval`.
