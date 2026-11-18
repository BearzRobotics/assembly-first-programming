# Chapter 19 — Native Windows Debugging

<!-- diagrams: 5 -->

**Prerequisites:** [Chapter 18](../18-building-a-windows-analysis-environment/README.md) (the bench, PE files, symbols), [Chapter 8](../08-dynamic-analysis-with-gdb/README.md) (GDB), [Chapter 6](../06-recognizing-compiler-output/README.md) (the Microsoft x64 section), [Book 1, Chapter 9](../../../book_001/chapters/09-functions/README.md) (calls and the stack).

**By the end of this chapter you can:**
- Start, attach to, break, step and inspect a Windows x64 program with a debugger, and say which of those steps you ran and which you read from the documentation.
- Read the Microsoft x64 calling convention in a live process: arguments in `rcx`, `rdx`, `r8`, `r9`, the shadow space, the return address, a fifth argument on the stack.
- Explain how a Windows x64 stack is unwound **from tables** (`.pdata`, `.xdata`) rather than from a frame-pointer chain, and decode those tables.
- Follow an exception from the faulting instruction to a handler, and distinguish first-chance from second-chance.
- Debug code in a DLL, and follow a call into a system API.
- Translate a GDB workflow into WinDbg commands, knowing which column of that translation you tested.

## 19.1 What this chapter ran, and what it did not

Chapter 18 explained the limit: no Windows is available here. For debugging that limit matters more, because a debugger is a conversation with an operating system. So this chapter is built on one trick that keeps it honest.

**Wine can act as a GDB server.** `winedbg --gdb --no-start PROGRAM.exe` starts a Windows program in Wine, stops it at its first instruction, prints a `target remote` address, and waits. Then ordinary **GDB** (17.1, the one you used in Chapter 8) connects, reads the DWARF debug information inside the PE file, and drives the process. Everything labelled "GDB session" below was run that way, by [`wgdb.sh`](wgdb.sh), and the output is what the program and GDB did in that setup. The program is a real PE file built by MinGW; the *operating system under it* is Wine's reimplementation.

```text
     what this chapter ran                              the Windows side (run on a Windows guest with cdb)
   ┌──────────┐  remote protocol  ┌──────────────┐     ┌──────────┐              ┌──────────────┐
   │   GDB    │ ◄───────────────► │ winedbg      │     │  WinDbg  │ ◄──────────► │ Windows      │
   │ (Linux)  │                   │ (gdbserver)  │     │ (Windows)│  debug API   │ process      │
   └──────────┘                   └──────┬───────┘     └──────────┘              └──────────────┘
                                         │ ptrace-like control (Wine)                  ▲
                                  ┌──────▼───────┐                                     │
                                  │ the PE file  │                          Windows: DebugActiveProcess,
                                  │ in a Wine    │                          WaitForDebugEvent (documented)
                                  │ process      │
                                  └──────────────┘
```

**A real Windows machine joined the bench late in the writing.** A Windows 11 virtual machine (build 10.0.22631, version 23H2, the one this book calls the *guest*) became reachable over `ssh`, with **WinDbg** installed. Its console engine, `cdb.exe`, is the same debugger engine without the window, and every command in this chapter marked **run on Windows 11 23H2 (10.0.22631)** was run with it, on the *same* PE files that the GDB sessions debug. The transcripts are kept in [`transcripts/`](transcripts/) and the prose test pins them; they were captured by [`capture_windows.py`](capture_windows.py) (`make windows`; it needs a guest of your own, see section 19.14, and the tests pass without one).

What differs from Windows in the Wine sessions, and what I do not claim: Wine's `KERNEL32`, `NTDLL` and the exception machinery are Wine's code, so any stop *inside* them (section 19.8) shows Wine's function names and Wine's addresses. WinDbg, x64dbg and the Windows debugging API were not run. The passages that still come only from documentation are marked **written from documentation, not run**. The instruction set, the calling convention, the PE file and the unwind tables are Windows's, because the compiler and the linker wrote them; the Windows transcripts then show the real operating system doing the same things. What is still **written from documentation, not run**: attaching to a running process, kernel debugging, crash dumps, time-travel debugging, x64dbg, and WinDbg's graphical windows.

The programs are built by `make` (MinGW-w64 gcc 13-win32, `-O0 -g`; DWARF inside the PE as in Chapter 18) and listed in section 19.12. Wine is run in a private prefix (`winerun.sh`, as in Chapter 18).

<!-- expect: x86_64-w64-mingw32-gcc --version | head -1 => 13-win32 -->
<!-- expect: gdb --version | head -1 => 17.1 -->

## 19.2 Starting and attaching

*Start under the debugger.* In GDB's case the debugger connects to a process that Wine created suspended. The two commands `wgdb.sh` runs are `winedbg --gdb --no-start` and `gdb ... -ex 'target remote localhost:PORT'`. `winedbg` itself documents the modes:

<!-- run: ./winerun.sh winedbg --help | head -9 -->
```text
Usage:
   winedbg <cmdline>       launch process <cmdline> (as if you were starting
                           it with wine) and run WineDbg on it
   winedbg <num>           attach to running process of wpid <num> and run
                           WineDbg on it
   winedbg --gdb <cmdline> launch process <cmdline> (as if you were starting
                           wine) and run gdb (proxied) on it
   winedbg --gdb <num>     attach to running process of wpid <num> and run
                           gdb (proxied) on it
```

`winedbg --gdb PID` attaches to a process that is already running, and `--no-start` (documented in `man winedbg`) prints the `target remote` command instead of launching GDB, so that any GDB-compatible front end can connect. Two facts from the manual that matter: `winedbg` quits after the first connection hangs up, and the debuggee does not get your terminal's standard output here, so a session prints what it needs from *inside* GDB (`x/s`, `p`), not from the program.

*Launching: run on Windows 11 23H2 (10.0.22631). Attaching: written from documentation, not run.* On Windows the same two operations are: launch under the debugger (WinDbg's **File ▸ Launch executable**, or `windbg prog.exe args`, or the console debugger `cdb prog.exe`) and attach (**File ▸ Attach to process**, or `windbg -p PID` / `cdb -p PID`). I ran the launch with `cdb` on the guest; the attach I only read. Both use the Windows debugging API: a debugger creates the process with a debug flag (`CreateProcess` with `DEBUG_PROCESS`) or attaches (`DebugActiveProcess`), then loops on `WaitForDebugEvent`, and gets events for process creation, thread creation, DLL load, exceptions and output. A debugger is the other end of that loop. When `cdb` starts a program the first stop, before any of the program's code, is the **initial breakpoint**: an `int 3` at `ntdll!LdrpDoDebuggerBreak+0x30`, in the system's loader code (this is the stop in `process_breakpoint`, Wine's version of it, that `wgdb.sh` hides). The transcripts of this chapter omit that first stop and the debugger's banner, and mask load addresses with `<addr>`: **Windows places the program at a random address on every run** (ASLR, Chapter 18), while Wine always put it at `0x140000000`.

> **Look it up.** Microsoft's "Debugging Tools for Windows" documentation (learn.microsoft.com, "Debugger Commands", "Debugging Using WinDbg"), "Debugging events" in the Win32 *Debugging Functions* reference (`WaitForDebugEvent`, `DEBUG_EVENT`), and `man winedbg`. I did not fetch those pages in this session; check the exact names there.

## 19.3 Breakpoints

A **software breakpoint** replaces one instruction byte with `int3` (0xCC), the same trick as Chapter 8. A **hardware breakpoint or watchpoint** uses the CPU's debug registers and costs no code change. Both work under Wine. First, the program the sessions use, [`samples/dbgdemo.c`](samples/dbgdemo.c): `main` loops three times calling `triple`, adds the result into a global `counter`, calls `total_weight` over a three-element array of structs, formats a line and writes it with `WriteFile`.

A breakpoint on the *first instruction* of `triple` (`break *triple`, with the star: the address, not "after the prologue") shows the state the caller left, which is the calling convention made visible:

<!-- listing: gdb/s1-entry.gdb -->
```text
set print frame-arguments none
# stop on the very first instruction of triple(1)
break *triple
continue
x/3i $pc
p/d $rcx
x/gx $rsp
x/i *(long *)$rsp
# run the prologue: push rbp ; mov rbp,rsp
stepi
stepi
x/2gx $rbp
bt
finish
```

<!-- run: ./wgdb.sh gdb/s1-entry.gdb out/dbgdemo.exe -->
```text
Breakpoint 1 at 0x140001480: file samples/dbgdemo.c, line 15.

Breakpoint 1, triple (x=...) at samples/dbgdemo.c:15
15	{
=> 0x140001480 <triple>:	push   %rbp
   0x140001481 <triple+1>:	mov    %rsp,%rbp
   0x140001484 <triple+4>:	mov    %ecx,0x10(%rbp)
$1 = 1
<stack>:	0x000000014000152a
   0x14000152a <main+48>:	add    %eax,-0x4(%rbp)
0x0000000140001481	15	{
0x0000000140001484	15	{
<stack>:	<stack>	0x000000014000152a
#0  0x0000000140001484 in triple (x=...) at samples/dbgdemo.c:15
#1  0x000000014000152a in main () at samples/dbgdemo.c:31
0x000000014000152a in main () at samples/dbgdemo.c:31
31	        sum += triple(i);
Value returned is $2 = 3
[Inferior 1 (Remote target) detached]
```

Read it. At the instruction `push %rbp` (the first of `triple`) the argument is in **`rcx`** (`$1 = 1`), not on the stack: the Microsoft x64 convention passes the first four integer or pointer arguments in `rcx`, `rdx`, `r8`, `r9`. The word at `rsp` is the **return address** `0x14000152a`, which is `main+48`, the instruction after the `call`. GDB's source-level `x=...` (hidden by `set print frame-arguments none`) would show garbage here: `x` is a local that the function has not yet stored; at `-O0` the prologue spills `ecx` into the caller's *home space* at `0x10(%rbp)`, the instruction `mov %ecx,0x10(%rbp)` visible in the listing. Two `stepi` commands run `push %rbp` and `mov %rsp,%rbp`, and `x/2gx $rbp` then shows the new frame: the saved `rbp` of the caller and, above it, the same return address.

```text
   A Microsoft x64 frame at -O0, in triple (stack grows down)             addresses are higher going up

                  ┌───────────────────────────┐
   caller's       │ ... caller's locals ...   │
   frame          ├───────────────────────────┤
                  │ shadow (home) space 32 B  │  ◄── reserved by the CALLER for rcx, rdx, r8, r9;
                  │   [rbp+0x10] ← ecx saved  │      the callee may spill its register arguments here
                  ├───────────────────────────┤
                  │ return address            │  ◄── [rbp+8]   0x14000152a  (main+48)
                  ├───────────────────────────┤
                  │ saved rbp                 │  ◄── [rbp]     after  push rbp ; mov rbp,rsp
                  └───────────────────────────┘
```

A **watchpoint** asks the CPU to stop when memory changes. `counter` starts at 100 and `main` adds the sum of the three `triple` results:

<!-- listing: gdb/s2-watch.gdb -->
```text
break main
continue
watch counter
continue
bt
p counter
delete
continue
```

<!-- run: ./wgdb.sh gdb/s2-watch.gdb out/dbgdemo.exe -->
```text
Breakpoint 1 at 0x1400014fa: file samples/dbgdemo.c, line 28.

Breakpoint 1, main () at samples/dbgdemo.c:28
28	{
Hardware watchpoint 2: counter

Hardware watchpoint 2: counter

Old value = 100
New value = 118
main () at samples/dbgdemo.c:33
33	    double w = total_weight(items, 3);
#0  main () at samples/dbgdemo.c:33
$1 = 118
[Inferior 1 (Remote target) exited with code 022]
```

`Old value = 100`, `New value = 118`: 100 + (3 + 6 + 9). A hardware watchpoint reports *after* the writing instruction has run, so the position shown is the next source line (33), not the line that changed the value (32). GDB prints the program's exit code in **octal** (`022` is 18, the `sum` that `main` returns): an old convention, and a classic way to misread a status.

*Run on Windows 11 23H2 (10.0.22631), with `cdb` on the same `dbgdemo.exe`.* `bp dbgdemo!triple` sets a breakpoint by symbol name: `cdb` found `triple` in the COFF symbol table of the file (a MinGW build has one; there is no PDB here, and `cdb` does not read DWARF). Then `g` runs to it, `r rcx` prints a register, `dq @rsp L1` prints one quadword at the stack pointer (the return address), `k 2` shows two frames, and `gu` ("go up") runs until the function returns:

<!-- listing: transcripts/windows-triple.txt -->
```text
cdb -c 'bp dbgdemo!triple; g; r rcx; dq @rsp L1; k 2; gu; r rax; q'
Breakpoint 0 hit
rcx=0000000000000001
<addr>  <addr>
Child-SP          RetAddr               Call Site
<addr> <addr>     dbgdemo!triple
<addr> <addr>     dbgdemo!main+0x30
rax=0000000000000003
```

The register `rcx` is 1 and the frame is `dbgdemo!triple` called from `dbgdemo!main+0x30`: `0x30` is 48, the `main+48` of the GDB session, so the two debuggers agree about the same instruction. After `gu`, `rax` is 3, the return value (`triple(1)`), in `rax` as in the System V convention. The rest of this table is *written from documentation, not run*: `bu module!function` is an *unresolved* breakpoint that survives the module being unloaded and loaded again, `bm pattern` sets breakpoints on every matching symbol, `ba w4 ADDRESS` is a hardware "break on access" (write, 4 bytes), and a conditional breakpoint is written with the debugger's expression language, for example `bp triple ".if (@rcx == 3) {} .else {gc}"`: stop only when the first argument is 3.

## 19.4 Stepping and examining state

`stepi` (WinDbg `t` for trace-into on one instruction) runs one instruction, `nexti` steps over a call (`p`), `finish` runs until the current function returns (`gu`, "go up"). Registers are `info registers` and `p $rcx` (`r`, `r rcx`, `? @rcx`), memory is `x/4gx $rsp` (`dq @rsp L4`), instructions are `x/5i $pc` (`u @rip L5`). The two most useful habits when the program has no symbols are the same as in Chapter 8: print the registers *at the function's first instruction* to learn its arguments, and print `x/s` on any argument that looks like a pointer.

The call to `WriteFile` in `main` is a good example, because it is a *system* call interface: five arguments, so the fifth cannot be in a register. `-O0` code loads `rcx`, `rdx`, `r8`, `r9` and puts the fifth on the stack at `0x20(%rsp)`, *above the shadow space*:

<!-- listing: gdb/s3-api.gdb -->
```text
# the call to WriteFile in main: 0x1400015d0 is the "call *%rax" after the arguments were loaded
break *0x1400015d0
continue
p/d $r8
x/s $rdx
x/gx $rsp+0x20
stepi
x/gx $rsp
x/gx $rsp+0x28
bt 2
```

<!-- run: ./wgdb.sh gdb/s3-api.gdb out/dbgdemo.exe -->
```text
Breakpoint 1 at 0x1400015d0: file samples/dbgdemo.c, line 37.

Breakpoint 1, 0x00000001400015d0 in main () at samples/dbgdemo.c:37
37	    WriteFile(GetStdHandle(STD_OUTPUT_HANDLE), line, (DWORD)n, &written, NULL);
$1 = 33
<stack>:	"sum=18 counter=118 weight=0.875\r\n"
<stack>:	0x0000000000000000
<wine> in __wine_spec_imp_WriteFile () from <winelib>/kernel32.dll
<stack>:	0x00000001400015d2
<stack>:	0x0000000000000000
#0  <wine> in __wine_spec_imp_WriteFile () from <winelib>/kernel32.dll
#1  0x00000001400015d2 in main () at samples/dbgdemo.c:37
[Inferior 1 (Remote target) detached]
```

The breakpoint is on the `call *%rax` instruction (address `0x1400015d0`: this build's address, fixed by the pinned compiler). At that instant `r8` is 33, the length of the line, `rdx` points at the text `sum=18 counter=118 weight=0.875`, and the fifth argument (the `lpOverlapped` pointer, `NULL`) is at `rsp+0x20`: 0. One `stepi` enters the callee. The address `rsp` now holds is the return address `0x1400015d2`, the instruction after the call, and the fifth argument has moved to `rsp+0x28`, because the call pushed eight bytes. **The name shown for the callee, `__wine_spec_imp_WriteFile` in Wine's `kernel32.dll`, is Wine's**: on Windows you would see `KERNEL32!WriteFile` (or `KERNELBASE!WriteFile`) if you had symbols for it. The mechanism, though, is the Windows one: the program called through its **import address table** (`__imp_WriteFile`, Chapter 18) and arrived in a DLL that is not part of the program.

*Run on Windows 11 23H2 (10.0.22631).* On Windows the same stop is in Microsoft's code, with Microsoft's names, and the arguments are the same registers:

<!-- listing: transcripts/windows-writefile.txt -->
```text
cdb -c 'bp KERNELBASE!WriteFile; g; r r8; da @rdx; dq @rsp+28 L1; k 2; q'
Breakpoint 0 hit
r8=0000000000000021
<addr>  "sum=18 counter=118 weight=0.875."
<addr>  "."
<addr>  00000000`00000000
Child-SP          RetAddr               Call Site
<addr> <addr>     KERNELBASE!WriteFile
<addr> <addr>     dbgdemo!main+0xd8
---
cdb -c 'bp KERNEL32!WriteFile; g; ln @rip; k 1; q'
Breakpoint 0 hit
(<addr>)   KERNEL32!WriteFile   |  (<addr>)   KERNEL32!WriteFileEx
Exact matches:
Child-SP          RetAddr               Call Site
<addr> <addr>     KERNEL32!WriteFile
```

The first session sets the breakpoint on `KERNELBASE!WriteFile`: `r8` is 0x21 (33, the length), `da @rdx` prints the ASCII text at `rdx` (the line the program is about to write; the `.` are the carriage return and line feed), and the quadword at `rsp+0x28` is 0, the fifth argument `lpOverlapped`, exactly where the Wine session found it. The call stack shows our `dbgdemo!main+0xd8` as the caller. The second session sets the breakpoint on `KERNEL32!WriteFile` instead and it is *also* hit: on this Windows, `KERNEL32` exports `WriteFile` as a small function of its own, which passes the call on to `KERNELBASE` (Chapter 20 follows this layering). I did not look at its instructions, so I do not say how it passes the call on.

## 19.5 Stack inspection: unwinding from tables

How does a debugger find the caller of a function? On x86 with frame pointers it can follow `rbp`. On Windows x64 the rule is different: **a function's stack effect is described by data**, so the debugger and the exception dispatcher can walk the stack even through optimized code that does not keep a frame pointer. The data is in two places.

- **`.pdata`**: an array of `RUNTIME_FUNCTION` records, each 12 bytes: the RVAs of the function's first byte and last byte, and the RVA of its unwind information. Sorted by address, so a lookup is a binary search on the instruction pointer.
- **`.xdata`**: the `UNWIND_INFO` structure per function: flags, the size of the prologue, an optional frame register, and an array of **unwind codes**, one per prologue operation that changes the stack (`PUSH_NONVOL`, `ALLOC_SMALL`/`ALLOC_LARGE`, `SET_FPREG`, `SAVE_NONVOL`, ...), recorded with the offset in the prologue at which it happens.

[`unwind.py`](unwind.py) decodes both. For `triple`:

<!-- run: python3 -I unwind.py out/dbgdemo.exe triple -->
```text
function triple  rva 0x1480..0x1492  size 18
  unwind info: version 1  flags -  prolog size 4  frame register rbp offset 0x0
    at prolog offset 4: SET_FPREG
    at prolog offset 1: PUSH_NONVOL rbp
```

Set that beside the function's actual first instructions (from `llvm-objdump`):

<!-- run: llvm-objdump -d --no-show-raw-insn --disassemble-symbols=triple out/dbgdemo.exe | sed -n 5,8p -->
```text
0000000140001480 <triple>:
140001480:     	pushq	%rbp
140001481:     	movq	%rsp, %rbp
```

The `push %rbp` is one byte, so the unwind code `PUSH_NONVOL rbp` is recorded at prolog offset 1 (after it executes). The `mov %rsp,%rbp` takes three bytes, so `SET_FPREG` is at offset 4, which is also the prolog size. **The tables describe the prologue; they do not describe the body.** From them an unwinder derives, for any instruction at or after offset 4: the frame is addressed from `rbp`, the return address is at `[rbp+8]`, the caller's `rbp` is at `[rbp]`, and the caller's `rsp` is `rbp+16`. For `total_weight`, whose prologue also reserves 16 bytes of locals:

<!-- run: python3 -I unwind.py out/dbgdemo.exe total_weight -->
```text
function total_weight  rva 0x1492..0x14fa  size 104
  unwind info: version 1  flags -  prolog size 8  frame register rbp offset 0x0
    at prolog offset 8: ALLOC_SMALL 16
    at prolog offset 4: SET_FPREG
    at prolog offset 1: PUSH_NONVOL rbp
```

and GDB confirms the arithmetic at a breakpoint after the prologue:

<!-- listing: gdb/s8-unwind.gdb -->
```text
break total_weight
continue
p (long)$rbp - (long)$rsp
x/2gx $rbp
bt 2
```

<!-- run: ./wgdb.sh gdb/s8-unwind.gdb out/dbgdemo.exe -->
```text
Breakpoint 1 at 0x1400014a1: file samples/dbgdemo.c, line 21.

Breakpoint 1, total_weight (v=0x140009000 <items>, n=3) at samples/dbgdemo.c:21
21	    double t = 0;
$1 = 16
<stack>:	<stack>	0x000000014000155c
#0  total_weight (v=0x140009000 <items>, n=3) at samples/dbgdemo.c:21
#1  0x000000014000155c in main () at samples/dbgdemo.c:33
[Inferior 1 (Remote target) detached]
```

`rbp - rsp` is 16, the `ALLOC_SMALL 16`; `x/2gx $rbp` shows the saved `rbp` and the return address `0x14000155c`; and `bt` names the caller `main` at exactly that address. (GDB walks this stack with the DWARF unwind data the compiler also wrote, `.debug_frame`. The two descriptions agree; that is a property of the compiler, not of GDB. A debugger that has only a PE and no PDB, like WinDbg on a stripped program, uses `.pdata`.)

```text
   instruction pointer ──► .pdata (sorted RUNTIME_FUNCTION[ ] )      .xdata (UNWIND_INFO)
                           ┌──────────────────────────────────┐      ┌───────────────────────────────┐
     rip = 0x14000148a ──► │ begin 0x1480  end 0x1492  ───────┼────► │ prolog size 4                 │
     (binary search)       │ begin 0x1492  end 0x14fa  ...    │      │ frame register rbp, offset 0  │
                           └──────────────────────────────────┘      │ code @4  SET_FPREG            │
                                                                     │ code @1  PUSH_NONVOL rbp      │
   unwinding one frame:  rsp' = rbp + 16 ; return address = [rbp+8] ; rbp' = [rbp] ; repeat
```

The same tables are what makes a stripped file debuggable. `crashme.exe` of section 19.11 has no symbols at all, and `.pdata` still gives you the boundaries of every function that calls anything (the lab in 19.11 uses it).

## 19.6 Exceptions

A Windows exception is delivered by the system, in two phases. A **first-chance** exception: the debugger, if attached, is told first, and if it does not handle it the system searches for a handler, walking the stack with the unwind tables. A **second-chance** exception: no handler took it, the debugger is told again, and if nobody handles it the process is terminated.

```text
      CPU fault (write to address 0)
         │
         ▼
   first chance ──► debugger notified ──► "continue, not handled"
         │                                       │
         ▼                                       ▼
   handlers: vectored handlers (AddVectoredExceptionHandler),
             then the frame handlers found through .pdata/.xdata (__try/__except)
         │
         ├── a handler returns EXCEPTION_EXECUTE_HANDLER ──► unwinds to its __except block, runs it
         ├── EXCEPTION_CONTINUE_EXECUTION ──► resumes at the faulting instruction
         └── nobody ──► second chance: debugger again, else the unhandled exception filter, then the process ends
```

[`samples/faults.c`](samples/faults.c) raises three exceptions on request, and installs a **vectored exception handler** that prints the exception record (the code, whether a violation was a read or a write, the address) and the faulting instruction's offset from the image base. Run in Wine without a debugger:

<!-- run[2]: ./winerun.sh out/faults.exe av -->
```text
exception C0000005 flags 0 rip=image+0x15EB write to address 0x0
```

<!-- run[2]: ./winerun.sh out/faults.exe div0 -->
```text
exception C0000094 flags 0 rip=image+0x1616
```

`0xC0000005` is `EXCEPTION_ACCESS_VIOLATION`, `0xC0000094` is `EXCEPTION_INT_DIVIDE_BY_ZERO`. Each handler exits with status 2. The faulting instruction of `av` is at image offset `0x15EB`; the debugger shows what is there:

<!-- listing: gdb/s4-fault.gdb -->
```text
continue
x/i $pc
info registers rax
bt 2
continue
```

<!-- run: ./wgdb.sh gdb/s4-fault.gdb out/faults.exe av -->
```text
Program received signal SIGSEGV, Segmentation fault.
0x00000001400015eb in crash_write () at samples/faults.c:30
30	    *p = 1;
=> 0x1400015eb <crash_write+20>:	movl   $0x1,(%rax)
rax            0x0                 0
#0  0x00000001400015eb in crash_write () at samples/faults.c:30
#1  0x000000014000167d in main (argc=2, argv=<stack>) at samples/faults.c:44
[Inferior 1 (Remote target) exited with code 02]
```

GDB stops at the **first chance** (`Program received signal SIGSEGV`), on the instruction `movl $0x1,(%rax)` with `rax` = 0. GDB's first `continue` passes the signal on to the program, so the program's own handler runs and exits with status 2 (shown as `02`). Telling the debugger *not* to pass the exception does something different, and instructive:

<!-- listing: gdb/s7-swallow.gdb -->
```text
handle SIGSEGV nopass
continue
p $pc
continue
p $pc
```

<!-- run: ./wgdb.sh gdb/s7-swallow.gdb out/faults.exe av -->
```text
Program received signal SIGSEGV, Segmentation fault.
0x00000001400015eb in crash_write () at samples/faults.c:30
30	    *p = 1;
$1 = (void (*)()) 0x1400015eb <crash_write+20>

Program received signal SIGSEGV, Segmentation fault.
0x00000001400015eb in crash_write () at samples/faults.c:30
30	    *p = 1;
$2 = (void (*)()) 0x1400015eb <crash_write+20>
[Inferior 1 (Remote target) detached]
```

Swallowing the exception resumes the same instruction, which faults again at the same address: the process is stuck in a loop of its own fault. That is the meaning of "handled" for a debugger: it must change the state (registers, memory, or the instruction pointer) or let the program's handlers run.

### Structured exception handling in the file

In C, Microsoft's compilers add `__try`/`__except`. The mechanism is not a runtime list of handlers: it is **data in `.xdata`**. [`samples/sehdemo.c`](samples/sehdemo.c) is built by clang for the Windows target (`-fms-extensions -fexceptions -fasync-exceptions`: the last flag is needed because, without it, clang assumes only a *call* can raise an exception and removes the handler around plain code; I found that out by looking at the unwind data of the first attempt, which had no handler). `unwind.py` decodes it, for the function with the handler:

<!-- run: python3 -I unwind.py out/sehdemo.exe | sed -n 1,9p -->
```text
function (no name)  rva 0x1000..0x10a4  size 164
  unwind info: version 1  flags EHANDLER UHANDLER  prolog size 10  frame register rbp offset 0x70
    at prolog offset 10: SET_FPREG
    at prolog offset 5: ALLOC_SMALL 112
    at prolog offset 1: PUSH_NONVOL rbp
  handler rva 0x1160
  scope: try 0x1026..0x1032  filter 0x10b0  except-block 0x1033
function (no name)  rva 0x10b0..0x10d6  size 38
  unwind info: version 1  flags -  prolog size 4  frame register -
```

Flags `EHANDLER UHANDLER` say the function has an exception handler and a termination handler; `handler rva 0x1160` is `__C_specific_handler`, imported from `NTDLL`, which the linker reaches by a small thunk (disassembly below). Then the **scope table**: the range of instructions of the `__try` (`0x1026`..`0x1032`), the *filter* function (`0x10b0`, the compiler's funclet that calls our `filter(...)`), and the address of the `__except` block (`0x1033`). Check them against the disassembly:

<!-- run: llvm-objdump -d --no-show-raw-insn --start-address=0x140001026 --stop-address=0x140001036 out/sehdemo.exe | tail -n +4 -->
```text
Disassembly of section .text:

0000000140001000 <.text>:
140001026:     	nop
140001027:     	movq	-0x30(%rbp), %rax
14000102b:     	movl	$0x1, (%rax)
140001031:     	jmp	0x1400010a2 <.text+0xa2>
140001033:     	movq	%rax, -0x40(%rbp)
```

<!-- run: llvm-objdump -d --no-show-raw-insn --start-address=0x140001160 --stop-address=0x140001166 out/sehdemo.exe | tail -n +4 -->
```text
Disassembly of section .text:

0000000140001000 <.text>:
140001160:     	jmpq	*0xf6a(%rip)            # 0x1400020d0
```

The faulting instruction `movl $0x1,(%rax)` is inside the range, and `0x1033` is the first instruction of the `__except` block (it saves the exception code). When the access violation happens, the system finds the function by `.pdata`, reads its `UNWIND_INFO`, calls its handler `__C_specific_handler` with the scope table, which calls the filter; the filter's `1` means "execute the handler", and the stack is unwound to `0x1033`. Run it (Wine; this is the Wine implementation of that dispatch) and under GDB:

<!-- run: ./winerun.sh out/sehdemo.exe -->
```text
caught C0000005
```

<!-- run: ./wgdb.sh gdb/s6-seh.gdb out/sehdemo.exe -->
```text
Program received signal SIGSEGV, Segmentation fault.
0x000000014000102b in ?? () from out/sehdemo.exe
=> 0x14000102b:	movl   $0x1,(%rax)
[Inferior 1 (Remote target) exited normally]
```

GDB stops at the first chance, on `0x14000102b`, inside the scope; after `continue`, the program handles it and exits normally (status 0). **No symbols**: this clang build has no DWARF, so GDB prints `?? ()` and the offset; the unwind tables alone made the dispatch work.

*Run on Windows 11 23H2 (10.0.22631), with `cdb`.* WinDbg reports exceptions as debug events. Here is `faults.exe av` under `cdb`: `g` runs until the first-chance exception, `.exr -1` prints the *exception record* of the last event, `r rip` and `k 2` show where, and a second `g` lets the program continue (its own vectored handler then prints its line and ends the process):

<!-- listing: transcripts/windows-fault.txt -->
```text
cdb -c 'g; .exr -1; r rip; k 2; g; q'
(PID.TID): Access violation - code c0000005 (first chance)
First chance exceptions are reported before any exception handling.
This exception may be expected and handled.
ExceptionAddress: <addr> (faults!crash_write+0x0000000000000014)
   ExceptionCode: c0000005 (Access violation)
  ExceptionFlags: 00000000
NumberParameters: 2
   Parameter[0]: 0000000000000001
   Parameter[1]: 0000000000000000
Attempt to write to address 0000000000000000
rip=<addr>
Child-SP          RetAddr               Call Site
<addr> <addr>     faults!crash_write+0x14
<addr> <addr>     faults!main+0x5f
exception C0000005 flags 0 rip=image+0x15EB write to address 0x0
```

The debugger says it itself: *"First chance exceptions are reported before any exception handling. This exception may be expected and handled."* `ExceptionCode c0000005`, and `Parameter[0]` = 1 (the access was a **write**; 0 is a read, 8 a data-execution-prevention violation: from Microsoft's `EXCEPTION_RECORD` documentation) and `Parameter[1]` = 0 (the address): the same two numbers the program's own handler printed as `write to address 0x0`. The faulting instruction is `faults!crash_write+0x14`, 0x14 = 20, the `crash_write+20` of the GDB session. And the program itself, run **natively** (no debugger), prints the same lines as under Wine, with the same instruction offsets and exit status:

<!-- listing: transcripts/windows-run.txt -->
```text
$ faults.exe av
exception C0000005 flags 0 rip=image+0x15EB write to address 0x0
status 2
$ faults.exe div0
exception C0000094 flags 0 rip=image+0x1616
status 2
$ host.exe
host: scale(4)=41 scale(5)=52
status 0
```

For the SEH program, `cdb` reports the same first-chance event at `sehdemo+0x102b` (inside the `__try` range of the scope table above), and when we `g` the exception is handled by the program's `__except` block, which prints `caught C0000005`:

<!-- listing: transcripts/windows-seh.txt -->
```text
cdb -c 'g; .exr -1; g; q'
(PID.TID): Access violation - code c0000005 (first chance)
First chance exceptions are reported before any exception handling.
This exception may be expected and handled.
ExceptionAddress: <addr> (sehdemo+0x000000000000102b)
   ExceptionCode: c0000005 (Access violation)
  ExceptionFlags: 00000000
NumberParameters: 2
   Parameter[0]: 0000000000000001
   Parameter[1]: 0000000000000000
Attempt to write to address 0000000000000000
caught C0000005
```

Still *written from documentation, not run*: `sxe av` (stop on the first chance of an access violation) and `sxd av` (ignore it) change what a *later* `g` does, `.ecxr` switches to the exception's context record, and `!analyze -v` summarizes a crash; for a crash dump (`.dmp`) `.ecxr` followed by `k` is the usual first step.

## 19.7 Debugging DLLs

`host.exe` loads a DLL at run time with `LoadLibraryA`, finds a function with `GetProcAddress` and calls it twice; [`samples/plug.c`](samples/plug.c) is the DLL (`plug_scale(x)` returns `x*10 + calls`). You want a breakpoint in code that is *not loaded yet* when the program starts. GDB's answer is a **pending breakpoint**: it remembers the name and resolves it when a library with that function is loaded.

<!-- listing: gdb/s5-dll.gdb -->
```text
set breakpoint pending on
break plug_scale
continue
bt 2
info sharedlibrary plug
p calls
finish
continue
p calls
```

<!-- run: ./wgdb.sh gdb/s5-dll.gdb out/host.exe -->
```text
Function "plug_scale" not defined.
Breakpoint 1 (plug_scale) pending.

Breakpoint 1, plug_scale (x=4) at samples/plug.c:8
8	    calls++;
#0  plug_scale (x=4) at samples/plug.c:8
#1  0x0000000140001507 in main () at samples/host.c:13
From                To                  Syms Read   Shared Object Library
<wine>  <wine>  Yes         out/plug.dll
$1 = 0
0x0000000140001507 in main () at samples/host.c:13
13	    int a = scale(4);
Value returned is $2 = 41

Breakpoint 1, plug_scale (x=5) at samples/plug.c:8
8	    calls++;
$3 = 1
[Inferior 1 (Remote target) detached]
```

The first message, `Function "plug_scale" not defined.`, is the pending state; GDB then reports the breakpoint inside `plug.dll`, with the DLL's own source file and line (`samples/plug.c:8`), because the DLL carries DWARF too, and `info sharedlibrary plug` shows the DLL that GDB found. `p calls` is 0 at the first stop and 1 at the second, and `finish` returns 41: `4*10 + 1`.

```text
   host.exe starts ──► breakpoint "plug_scale" is PENDING
        │
        ▼  LoadLibraryA("plug.dll")  ──►  the loader maps plug.dll ──► DllMain(DLL_PROCESS_ATTACH)
        │                                   │
        │                                   ▼  the debugger gets a DLL-load event: GDB reads plug.dll's symbols,
        ▼                                      the pending breakpoint becomes real
   GetProcAddress ──► scale(4) ──► breakpoint hit in plug.dll
```

*Run on Windows 11 23H2 (10.0.22631).* In WinDbg, `sxe ld:plug` breaks when a module whose name contains `plug` loads; `bu plug!plug_scale` sets the *unresolved* breakpoint that is applied when it appears; `lm m plug` lists the loaded modules that match:

<!-- listing: transcripts/windows-dll.txt -->
```text
cdb -c 'sxe ld:plug; g; lm m plug; bu plug!plug_scale; g; k 1; q'
start             end                 module name
<addr> <addr>   plug       (deferred)
Breakpoint 0 hit
Child-SP          RetAddr               Call Site
<addr> <addr>     plug!plug_scale
```

The first `g` stops at the DLL's load event (the `lm` shows `plug` with its symbols still `(deferred)`: not read until needed), and the second stops in `plug!plug_scale`, called from the program. Still *written from documentation, not run*: `.reload /f plug.dll` forces the module's symbols to reload, and `!dh plug` dumps its PE headers.

## 19.8 Following Windows API calls

Three levels of "following an API call" are in this book, and it helps to separate them.
1. **At the call site** (section 19.4): break on the instruction that calls through the import table; the arguments are in `rcx`, `rdx`, `r8`, `r9` and the stack. Works anywhere.
2. **Inside the system DLL**: one `stepi` more, and you are in `KERNEL32` or `KERNELBASE` (and, from there, `NTDLL`'s `NtWriteFile`): on Windows these are Microsoft's, and with symbols from Microsoft's symbol server you see their names. Here the same stop is in Wine's code and Wine's names.
3. **From the outside, without breakpoints**: a tracer logs every call. Wine has one (`WINEDEBUG=+relay`), Windows has Process Monitor and API-monitoring tools. That is Chapter 20.

## 19.9 GDB and WinDbg side by side

| Task | GDB (run in this chapter) | WinDbg / `cdb` (✓ = run on Windows 11 23H2, 10.0.22631; the others are from documentation) |
|---|---|---|
| Launch | `winedbg --gdb --no-start` + `target remote` | `windbg prog.exe`, `cdb prog.exe` ✓ |
| Attach | `winedbg --gdb PID` | `windbg -p PID` |
| Continue | `continue` | `g` ✓ |
| One instruction / over a call | `stepi` / `nexti` | `t` / `p` |
| Run until return | `finish` | `gu` ✓ |
| Breakpoint at an address or symbol | `break *ADDR` | `bp ADDR`, `bp module!func` ✓ |
| Breakpoint on a name not yet loaded | `set breakpoint pending on` | `bu module!func` ✓ |
| Break on write | `watch VAR` | `ba w4 ADDR` |
| Conditional breakpoint | `break X if $rcx == 3` | `bp X ".if (@rcx == 3) {} .else {gc}"` |
| Registers | `info registers`, `p $rcx` | `r`, `r rcx` ✓ |
| Memory | `x/4gx $rsp`, `x/s $rdx` | `dq @rsp L4` ✓, `da @rdx` ✓ |
| Disassemble | `x/5i $pc` | `u @rip L5`, `uf func` |
| Stack | `bt` | `k` ✓, `kb` ✓, `kp` |
| Symbol for an address | `info symbol ADDR` | `ln ADDR` ✓ |
| Loaded modules | `info sharedlibrary` | `lm` ✓ |
| Exception handling | `handle SIGSEGV nopass` | `.exr -1` ✓; `sxe av`, `sxd av`, `.ecxr` |
| Break when a DLL loads | pending breakpoint | `sxe ld:name` ✓ |

The two debuggers differ in what they know about Windows. GDB sees "signals"; WinDbg sees Windows' exception records, the process and thread environment blocks (`!peb`, `!teb`), handles (`!handle`), and the kernel. For a first look, GDB over Wine is enough to learn the *mechanics*; for real Windows behaviour you need WinDbg or x64dbg in the guest of Chapter 18.

## 19.10 Guided exercises

The programs are built by `make` in this chapter's directory (`out/`). Write your finding for each in a few lines, with the command that shows it, before you check [the answers](../../exercises/solutions/README.md).

1. **The first instruction.** With `break *triple` on `dbgdemo.exe`, what is in `rcx`, what is the word at `rsp`, and which instruction does it point at? Why is the `x` shown in the frame line garbage?
2. **Who changes `counter`?** With a watchpoint on `counter`, at which source line does GDB stop, and why is that not the line that wrote the value? What are the old and new values?
3. **Unwind by hand.** For `total_weight`, write from `unwind.py`'s output where the return address is and what `rsp` the caller has after the return, for an instruction after the prologue. Check it with GDB at the breakpoint of `s8-unwind.gdb`.
4. **Which instruction divides?** Run `faults.exe div0` and read the offset it prints. Find the instruction at that offset with `llvm-objdump` and the function it is in with `unwind.py`.
5. **The DLL's counter.** In the `host.exe` session, what is `calls` at each stop in `plug_scale`, and what do the two calls return? Where in the unwind data of `plug.dll` would the function appear?
6. **Swallowing.** Use `handle SIGSEGV nopass` on `faults.exe av` and explain what the two stops tell you about "handling" an exception.

## 19.11 Independent challenge: `crashme.exe`

`out/crashme.exe` is yours (stripped: no names, no DWARF); `samples/crashme.c` is the answer key and the checker's reference. Its only argument is a small integer, and it reports an exception with the same kind of handler as `faults.exe`. **Find every argument from 0 to 9 that makes it fail, and for each say: the exception code, the offset of the faulting instruction, and which function the instruction belongs to**, using `.pdata` to find the function boundaries. Then say which functions are *called* on the way to the fault (the chain from `main`): use GDB at the breakpoint, the return addresses on the stack and the `.pdata` ranges. Finally, explain why one of the failing arguments reports an offset that is not inside the image at all.

## 19.12 Documentation exercise

1. In `man winedbg`, find the option that makes `winedbg` print a `target remote` command instead of starting GDB. Confirm with `wgdb.sh` that this is what happens.
2. In Microsoft's "x64 calling convention" documentation, find how many bytes of shadow space the caller must reserve and in which registers the first four integer arguments go. Confirm both in the sessions of 19.3 and 19.4.
3. In the GDB manual (`info gdb`, node "Signals"), find what `handle SIGSEGV nopass` does and how it differs from `nostop`. Confirm with `s7-swallow.gdb`.

## 19.13 Summary

- A Windows program can be debugged on this bench through GDB and Wine's gdbserver; the result is real for the instructions, calling convention and unwind data, and Wine's own for the operating system. WinDbg and x64dbg were not run.
- In the Microsoft x64 convention the first four arguments are in `rcx`, `rdx`, `r8`, `r9`, the caller reserves 32 bytes of shadow space, and a fifth argument sits above it.
- Stack unwinding is table-driven: `.pdata` locates a function, `.xdata` describes its prologue, and handlers and scope tables for `__try`/`__except` are in the same data.
- An exception has a first chance (the debugger) and, if nothing handles it, a second chance; a debugger that "continues" without handling re-runs the faulting instruction.
- A pending breakpoint solves "the code is not loaded yet"; DLLs carry their own symbols or PDBs.

**What to carry forward.** Chapter 20 follows the same boundary from the outside: the layers `KERNEL32`, `KERNELBASE`, `NTDLL`, the handle table, the registry and DLL loading, with Wine's tracing standing in for Process Monitor. Chapter 21 uses message loops and resources, and Chapter 22 compares Windows and Linux builds, where the Microsoft x64 frame of 19.3 meets the System V frame of Book 1.

## 19.14 The programs and commands behind the pinned output

`make` builds `out/`: `dbgdemo.exe`, `faults.exe`, `host.exe`, `plug.dll`, `crashme.exe` (stripped) and `crashme-sym.exe` (its twin with names), all by MinGW-w64 gcc 13-win32, and `sehdemo.exe` by clang 21.1.8 and `lld-link`. `make test` runs [`check_ch19.py`](../../exercises/solutions/ch19/check_ch19.py) and the prose check; `make readme` regenerates this file from `README.tmpl.md`. `wgdb.sh` is the whole debugging setup (a few lines of shell): read it. Edit the template, not the README: the README is generated.
