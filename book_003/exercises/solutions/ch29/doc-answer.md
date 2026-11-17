# Documentation exercise: default actions of signals

`man 7 signal`, "Standard signals": the default action of SIGSEGV and SIGABRT is **Core** (terminate and dump core); of SIGTERM, **Term**
(terminate). A shell reports a process killed by signal N as exit status 128 + N: SIGABRT is 6 → 134, SIGSEGV is 11 → 139, SIGTERM is 15 →
143, SIGFPE is 8 → 136.

Experiment (`check_ch29.py` runs it): start `stall spin`, send each signal, read the status. With the **ReleaseFast** build (`out/fast/bin/stall`): 139, 134 and
143 as predicted. With the **Debug** build (`zig-out/bin/stall`): SIGSEGV sent from outside ends with **134**, not 139. The surprise is the point of the
chapter: Zig's start-up code installs its own SIGSEGV handler in the safe modes, which prints the "Segmentation fault at address" report and the stack
trace and then calls `abort()`; the signal was caught, so the process died of the *abort* (SIGABRT, 6), not of SIGSEGV. ReleaseFast installs no handler and the
kernel's default action (core dump, status 139) applies.
