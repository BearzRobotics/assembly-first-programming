# Appendix H — GDB Reference

The GDB commands a reverse engineer uses, in the order of an investigation. Official source: the GDB manual, cached as [gdb.pdf](../../reference/manuals/gnu/gdb.pdf) (GNU Free Documentation License) and online at [sourceware.org/gdb/current/onlinedocs/gdb.html](https://sourceware.org/gdb/current/onlinedocs/gdb.html). **How this appendix was checked:** GDB 17.1 (Ubuntu). One session, `samples/gdbdemo.gdb` on the stripped-of-source program `samples/out/appdemo` (no `-g`: the position of a reverse engineer), is run by `make test` and its output is pinned below. The rest of the commands are listed from the manual and have been *used by the scripts of [Chapter 9](../chapters/09-dynamic-analysis-with-gdb/README.md)*, where the tests run them; H.3 says which. Book 1 introduces the debugger in [Book 1, Chapter 22](../../book_001/chapters/22-debugging/README.md) (and its commands in [Book 1, Appendix E](../../book_001/appendices/E-debugger-and-tools.md)); this appendix concentrates on what is different when you have no source and no symbols.

## H.1 A session

The script (shown here, and run by the test):

<!-- listing: samples/gdbdemo.gdb:1-15 -->
```text
set pagination off
set confirm off
set debuginfod enabled off
set disassembly-flavor intel
break sum
run
bt
x/3i $pc
info registers rip
display/i $pc
stepi
undisplay 1
info breakpoints
finish
print $rax
```

Its output (`gdb -batch -x samples/gdbdemo.gdb samples/out/appdemo`, with the start-up lines removed). Without debug information GDB knows function *names* (from the symbol table) but no arguments, no source lines and no types, so `print` and `info args` have nothing to say about locals: you read registers and memory yourself.

<!-- run: samples/gdbrun.sh samples/gdbdemo.gdb samples/out/appdemo -->
```text
Breakpoint 1 at 0x4011df

Breakpoint 1, 0x00000000004011df in sum ()
#0  0x00000000004011df in sum ()
#1  0x0000000000401316 in main ()
=> 0x4011df <sum>:      test   rdi,rdi
   0x4011e2 <sum+3>:    je     0x4011fc <sum+29>
   0x4011e4 <sum+5>:    mov    eax,0x0
rip            0x4011df            0x4011df <sum>
0x00000000004011e2 in sum ()
1: x/i $pc
=> 0x4011e2 <sum+3>:    je     0x4011fc <sum+29>
Num     Type           Disp Enb Address            What
1       breakpoint     keep y   0x00000000004011df <sum>
        breakpoint already hit 1 time
0x0000000000401316 in main ()
$1 = 50
```

Notice the `finish`: it ran until `sum` returned to `main` and the result, in `rax`, is the sum of the list (50). Two things to keep in mind for any binary you did not build: the program runs **with address-space randomization turned off** under GDB (so addresses differ from a normal run: the book's PIE examples say so), and a program may detect that it is being debugged ([Chapter 27](../chapters/27-difficult-samples/README.md)).

## H.2 Commands, by job

**Start, stop, step.** `run [args] [< file]`, `starti` (stop at the very first instruction, before any library code), `start` (stop at `main`, needs the symbol), `continue`, `stepi` (one instruction, enters calls), `nexti` (one instruction, steps over calls), `finish` (run until the current function returns), `until ADDR`, `kill`.

**Breakpoints.** `break *0xADDR` (an address; use this when you have no names), `break NAME`, `tbreak` (once), `delete N`, `disable N`, `info breakpoints`, `condition N EXPR`, `ignore N COUNT`, `hbreak` (hardware), `watch *(int*)0xADDR` (stop when memory changes), `rwatch`/`awatch` (read / any access; `awatch` refuses an expression that depends on a register: compute the address first, as [Chapter 10](../chapters/10-following-data-through-a-program/README.md) does), `catch syscall NAME`, `catch signal`, `commands N ... end` (run commands when hit; `silent` hides the stop message).

**Look at things.**

| You want | Command |
|---|---|
| the stack of calls | `bt`, `bt full`; `frame N`, `up`, `down` |
| registers | `info registers`, `info registers rip rdi`, `p $rax`, `p/x $eflags`, `info all-registers` (vector registers) |
| memory, as words | `x/4gx ADDR` (four 8-byte hex), `x/8wx` (4-byte), `x/16bx` (bytes), `x/s ADDR` (a string), `x/3i ADDR` (instructions) |
| the instructions | `disassemble`, `disassemble /r ADDR,+32` (raw bytes), `set disassembly-flavor intel` |
| every time you stop | `display/i $pc`, `display/x $rax`, `undisplay N` |
| the memory map | `info files` (sections), `info sharedlibrary`, `info proc mappings` (it crashed GDB 17.1 once during this book's work: the labs read `/proc/PID/maps` instead) |
| symbols | `info functions REGEX`, `info symbol ADDR`, `info line *ADDR` |

**Change things.** `set $rax = 5`, `set {int}0xADDR = 7`, `set var NAME = V` (with debug info), `jump *ADDR` (continue elsewhere), `call FUNC(ARGS)` (call a function in the program), `return` (pop a frame). The patching and bypass examples are in [Chapter 9](../chapters/09-dynamic-analysis-with-gdb/README.md).

**Record and replay.** `record full`, then `reverse-stepi`, `reverse-continue`, `reverse-finish`: step backwards through what just happened (slow, and limited to the recorded region).

**Core files and snapshots.** `gcore FILE` writes a core file of a live process; `gdb PROGRAM CORE` reads one. This machine pipes crash dumps to a crash reporter, so the book makes cores with `gcore`.

**Scripting.** `source FILE.gdb`, `python ... end` (the Python API: `gdb.execute`, `gdb.parse_and_eval`), `define NAME ... end`, `printf "%d\n", $rax`, `set logging file F` / `set logging enabled on`.

**Settings worth knowing.** `set pagination off` (for scripts), `set confirm off`, `set disassembly-flavor intel`, `set follow-fork-mode child` (follow a `fork`), `set detach-on-fork off`, `set startup-with-shell off` (**note:** `run < file` then silently does nothing, found in [Chapter 10](../chapters/10-following-data-through-a-program/README.md)), `set debuginfod enabled off` (stop GDB from asking to download symbols), `set environment NAME=V`, `set args ...`, `show args`.

## H.3 Which of these the book actually ran

The scripts of Chapter 9 use `starti`, `break`, `tbreak`, `catch syscall`, `watch`, `condition`, `commands`/`silent`/`end`, `record` with `reverse-stepi` and `reverse-continue`, `gcore`, and `python`. The test pins that each is in a script of that chapter (so the claim "Chapter 9 ran it" is checked): `gcore` <!-- expect: grep -ho 'gcore' ../../../chapters/09-dynamic-analysis-with-gdb/gdb/*.gdb | head -1 => gcore -->, `reverse-continue` <!-- expect: grep -ho 'reverse-continue' ../../../chapters/09-dynamic-analysis-with-gdb/gdb/*.gdb | head -1 => reverse-continue -->, and `catch syscall` <!-- expect: grep -ho 'catch syscall' ../../../chapters/09-dynamic-analysis-with-gdb/gdb/*.gdb | head -1 => catch syscall -->. The remaining commands in H.2 (`hbreak`, `rwatch`, `ignore`, `define`, `set follow-fork-mode`, `info all-registers`, `call`, `return`, `jump`) are from the manual and were **not run** for this book.

## H.4 The Linux system-call view

`catch syscall write` stops at the entry and exit of each `write`; at the stop, the number is in `rax` (as `-38`, `ENOSYS`, on entry: how the Chapter 9 scripts tell entry from exit) and the arguments are in `rdi`, `rsi`, `rdx`, `r10`, `r8`, `r9` ([Appendix D](D-system-v-amd64-calling-convention.md)). With the string pointer in `rsi`, `x/s $rsi` shows what is being written. Under glibc 2.43 the stop appears inside `__internal_syscall_cancel`, because the cancellable system calls go through that helper ([Chapter 14](../chapters/14-system-and-library-interfaces/README.md)); under `strace` the same call is simply `write(1, "...", 14)`.

## H.5 LLDB, for the other debugger

LLDB (LLVM 21.1.8 here) does the same jobs with different spellings: `breakpoint set -a ADDR`, `process launch`, `thread step-inst`, `register read`, `memory read -s8 -c4 -fx ADDR`, `disassemble -s ADDR -c 3`, `bt`. [Book 1, Appendix E](../../book_001/appendices/E-debugger-and-tools.md) has the checked table; Book 2 uses GDB because Ghidra's debugger, Python scripting and most write-ups assume it.
