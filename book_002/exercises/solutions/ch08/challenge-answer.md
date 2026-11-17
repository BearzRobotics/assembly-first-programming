# Chapter 8, independent challenge: `guard2`

**The two checks.** *Static first:* `python3 -I ../07-static-analysis/imports.py out/guard2-stripped` lists `ptrace` (the self-tracing check, as in §8.13) and `fopen`, `fgets`, `fclose`, `strncmp`, `atoi`; `strings -a out/guard2-stripped` shows `/proc/self/status`, `TracerPid:` and the two messages `debugger detected (proc)` and `debugger detected (ptrace)`. A program that opens `/proc/self/status` and looks for `TracerPid:` is asking the kernel who is tracing it (the field is 0 when no one is).

**Check 1 (proc)** comes first: under GDB the program prints `debugger detected (proc)` and exits 98, because the kernel reports GDB's pid as the tracer. **Check 2 (ptrace)** is the one of §8.13 and would print `debugger detected (ptrace)` and exit 99.

**The bypass** is `challenge-guard2.gdb`, run from the chapter directory with `./gdbb.sh ../../exercises/solutions/ch08/challenge-guard2.gdb out/guard2-stripped`: it overwrites the path in the `openat` call with `lab/clean-status` (a file whose `TracerPid:` is 0), and sets the result of `ptrace` to 0. The program then prints `access code: 2718`.
