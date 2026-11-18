# Chapter 29 — Debugging Systems Software

<!-- diagrams: 6 -->

Debugging a systems program is debugging with some of the usual comforts removed. The failure may happen in a process you did not start
and cannot restart, in a program with no standard output (a boot loader, an interrupt handler), on a machine that is an emulator, or only once in a
thousand runs. This chapter collects the tools for those cases and, as in Book 1's Chapter 22 and Book 2's Chapter 8, runs every one of them
against a program that fails on purpose. It is the last chapter of the Book 3 tools part; the capstone projects will lean on it.

**Prerequisites.** [Book 1, Chapter 22](../../../book_001/chapters/22-debugging/README.md) (a debugger session, printing, tests) and
[Book 2, Chapter 8](../../../book_002/chapters/08-dynamic-analysis-with-gdb/README.md) (gdb scripting, watchpoints, `gcore`). In this book:
Chapter 3 (Zig's build modes), Chapter 5 (threads and the futex), Chapter 7 (allocators), and Chapters 16 to 18 (the kernel of section 29.10).

**By the end of this chapter you can:**

- read a Zig panic and its stack trace, and say which build modes produce one and which silently continue;
- use `llvm-symbolizer`, gdb and lldb on Zig programs, knowing what each can and cannot show in Zig 0.17.1;
- find a leak, a use-after-free and a double free with `std.heap.DebugAllocator`, and when valgrind helps;
- attach to a running program, or explain why the kernel refused, and take a core dump of a process that is merely stuck;
- diagnose a deadlock and a lost wake-up from outside, and a data race with ThreadSanitizer;
- debug freestanding code under QEMU with gdb and with the emulator's own event log, and say what differs on real hardware;
- shrink a failing input with delta debugging and find the commit that broke something with `git bisect run`.

## 29.1 What kind of failure is it?

Before choosing a tool, name the failure. The same four kinds come up in every systems program, and each points at different tools:

```text
  What you see                    Kind          First tools
  ------------------------------  ------------  ---------------------------------------------
  the process dies (signal)       crash         the panic text, core file, gdb on the core
  it prints the wrong thing       wrong answer  a test that fails, git bisect, printing
  it runs and never finishes      hang          /proc, strace -p, gdb -p, thread backtraces
  it works, then gets slow/big    leak/growth   DebugAllocator, valgrind, /proc/PID/status
```

A hang that uses no CPU is a *wait* (a lock, a futex, a read that never returns); a hang that uses 100% is a *loop*. `/proc/PID/stat` tells
them apart in one glance (state `S` or `R`), and that is the first thing to look at. A fifth kind, memory corruption, usually looks like
one of the four, somewhere else and later; the tools for it are in 29.6.

## 29.2 The lab programs

Four small programs, all built by `make` with Zig 0.17.1:

| Program | What it is for |
|---|---|
| `fault NAME` | one program, many ways to fail: `index`, `overflow`, `unwrap`, `unreach`, `divzero`, `explicit`, `segv`, `uaf`, `doublefree`, `leak`, `recurse`, `doublefree_kept`, `trace` |
| `stall NAME` | programs that do not crash and do not finish: `deadlock`, `spin`, `block`, `race` |
| `crashy` | reads text and expands `%N` escapes; has a bug that only some inputs reach (section 29.11) |
| `hang` | the challenge: it never finishes, and you have to say why without reading it |

`fault` takes its scenario from the command line. Each failure is placed in a `noinline` function with a run-time argument, because an
optimizer that can see the whole program would remove a bug it can prove:

<!-- listing: src/fault.zig:5-10 -->
```zig
const Scenario = enum { ok, index, overflow, unwrap, unreach, divzero, explicit, segv, uaf, doublefree, leak, recurse, doublefree_kept, trace };

// A noinline function with a runtime argument: the optimizer cannot see through it, so the failure really happens.
noinline fn at(items: []const u32, i: usize) u32 {
    return items[i];
}
```

The Debug build is the one in `zig-out/bin/`; `make` also builds ReleaseSafe and ReleaseFast copies in `out/safe` and `out/fast`, a build with ThreadSanitizer
in `out/tsan` and one for valgrind in `out/vg` (section 29.6 says why that one is different). Every transcript below is run by the book's tests;
`run_fault.sh` runs one scenario and prints what it did *tidied* by `tidy.py`: thread ids and addresses removed (they change every run), and Zig's
three-line source excerpt under each frame dropped to keep the pinned text short.

## 29.3 Panics, and what the build mode decides

Zig turns most programmer mistakes into **panics**: a failed bounds check, an integer overflow, a division by zero, a `.?` on null, `unreachable`, an explicit `@panic`. A
panic prints a message and a stack trace to standard error and then calls `abort`. The first scenario indexes four items with 7:

<!-- run: ./run_fault.sh debug index -->
```text
$ ./run_fault.sh debug index
panic: index out of bounds: index 7, len 4
fault.zig:9:17 in at
fault.zig:44:54 in main
start.zig:827:30 in callMain
start.zig:248:5 in _start
killed by signal ABRT (6)
```

Reading it from the top: the message (`index out of bounds: index 7, len 4`, with the numbers: the check reports what it saw), the frame where the check
failed (`fault.zig:9:17`, line 9, column 17, inside `at`), who called it (`main`, line 44), and two frames of Zig's own start-up code that are never your
bug. Untidied, each frame also carries the source line and a caret under the column:

```text
$ ./raw_trace.sh unwrap
thread N panic: attempt to use null value
fault.zig:46:70: 0xADDR in main (fault.zig)
        .unwrap => std.debug.print("value {d}\n", .{first_even(&data).?}),
                                                                     ^
start.zig:827:30: 0xADDR in callMain (std.zig)
```

The trace is printed by Zig's own code, which reads the program's DWARF debug information (29.4): no debugger is involved. The process then ends by `SIGABRT`
(the last line of `run_fault.sh`'s output; a shell reports it as exit status 134, which is 128 + 6).

**Which builds panic?** The checks are the *safety* of the build mode (Chapter 3). The same bug in the three modes:

<!-- run: ./variants.sh -->
```text
$ ./variants.sh
scenario   debug                        ReleaseSafe                  ReleaseFast
index      signal ABRT                  signal ABRT                  exit 0
overflow   signal ABRT                  signal ABRT                  exit 0
unwrap     signal ABRT                  signal ABRT                  exit 0
divzero    signal ABRT                  signal ABRT                  signal FPE
explicit   signal ABRT                  signal ABRT                  signal ABRT
segv       signal ABRT                  signal ABRT                  signal SEGV
```

Read the ReleaseFast column carefully. Three of the six bugs end with exit status 0: the program printed a value that was never there (the out-of-bounds read, the
wrapped sum, the null that was used) and nothing complained. That is *undefined behaviour*: Zig promised nothing, and an optimizer may do anything. The
division by zero is different only because the hardware itself objects (`SIGFPE`); `explicit` still panics because `@panic` is a call, not a check. And
the segmentation fault: in the safe builds it also ends in an *abort* (`ABRT`), not in `SEGV`: Zig's start-up code installs a handler that prints the
report you see below and then aborts.

<!-- run: ./run_fault.sh safe segv -->
```text
$ ./run_fault.sh safe segv
Segmentation fault at address 0x0
fault.zig:55:28 in main
start.zig:827:30 in callMain
start.zig:248:5 in _start
killed by signal ABRT (6)
```

(Chapter 2 showed how to turn that handler off with `std_options`; a service that wants the kernel's own `SIGSEGV` and its core file does.) Two consequences for
debugging: test with the safe modes, ship what you decided to ship, and when a bug "only happens in the optimized build", suspect undefined behaviour first and run
that build as ReleaseSafe.

**Printing the trace yourself.** `std.debug.dumpCurrentStackTrace(.{})` writes the same trace without failing; scenario `trace`:

<!-- run: ./run_fault.sh debug trace -->
```text
$ ./run_fault.sh debug trace
fault.zig:90:44 in main
start.zig:827:30 in callMain
start.zig:248:5 in _start
still running
exit status 0
```

Stack overflow ends like any fault, but the trace is enormous: the first and last lines are all this page shows. Zig stops the trace after 10001 frames (its own message says "Stopping trace after 10001 frames"), and `grep -c 'in recurse'` counts that many lines of the trace:

<!-- run: ./run_fault.sh debug recurse | sed -n '1p;$p' -->
```text
$ ./run_fault.sh debug recurse | sed -n '1p;$p'
Segmentation fault at address ADDR
killed by signal ABRT (6)
```

<!-- expect: ./run_fault.sh debug recurse | grep -c 'in recurse' => 10001 -->

## 29.4 Debug symbols: what a Zig binary carries

A trace with file names and line numbers needs the *line table*; a debugger that shows variables needs the *type and location* information. Both are DWARF
(Book 2, Chapter 14), in `.debug_*` sections of the ELF file:

<!-- run: ./dwarf.sh language -->
```text
$ ./dwarf.sh language
DW_AT_language (DW_LANG_Zig)
DW_AT_producer ("zig 0.17.1")
```

The language is `DW_LANG_Zig`, the producer the compiler's version: a tool that does not know the language may not know how to show its types (29.5). All three build
modes keep the information unless told to strip it:

<!-- run: ./dwarf.sh sections -->
```text
$ ./dwarf.sh sections
debug  12 sections: abbrev aranges info line line_str loc loclists pubnames pubtypes ranges rnglists str
safe    8 sections: abbrev info line loc pubnames pubtypes ranges str
fast    8 sections: abbrev info line loc pubnames pubtypes ranges str
```

The Debug build has more (address ranges, location lists) and is much bigger; the two release builds keep the minimum that gives line tables and types:

```text
$ ls -l zig-out/bin/fault out/safe/bin/fault out/fast/bin/fault | awk '{printf "%9d  %s\n", $5, $9}'
  4314248  out/fast/bin/fault
  4291336  out/safe/bin/fault
 14087032  zig-out/bin/fault
```

**Mapping an address to a line.** A trace from a log file, or a crash report from a customer, is a list of addresses; for the addresses you need a tool that reads the DWARF. The
binutils tool from Book 1 does not manage here:

<!-- run: ./symbolize.sh addr2line -->
```text
$ ./symbolize.sh addr2line
addr2line: DWARF error: unknown format content type 8193
```

(`symbolize.sh` takes the address of the frame in `at` from a real panic. `unknown format content type 8193` is a line-table field this binutils does not know; the result depends on the binutils version, and I did not look into which DWARF feature it is.) `llvm-symbolizer`
from the LLVM tools handles it:

<!-- run: ./symbolize.sh -->
```text
$ ./symbolize.sh
fault.at
fault.zig:9:17
```

That is the whole workflow for a trace you did not produce: addresses in, function and `file:line:column` out. (The address is only meaningful for *this build*: keep the binary that produced a crash report,
or a build you can reproduce exactly.)

## 29.5 gdb and lldb on Zig: what works in 0.17.1

Chapter 4 found that gdb and lldb each see half of a Zig program. With a real failure in front of us the picture is clearer and a little better than that chapter's summary, so here it is
from the same program. The plan for a crash: let the program run to the moment it aborts (`catch signal SIGABRT`) and then walk *up* the stack to your own frame; the interesting frame is
never the one the debugger stops in. The gdb session is a script:

<!-- listing: sessions/index.gdb -->
```text
set pagination off
set debuginfod enabled off
catch signal SIGABRT
run
frame function fault.at
p i
p *items.ptr@items.len
frame function fault.main
p arg
p data
x/4dw &data
```

<!-- run: ./dbg.sh gdb -->
```text
$ ./dbg.sh gdb
#8  fault.at (items=..., i=7)
$1 = 7
$2 = {1, 3, 5, 7}
#9  fault.main (init=...) at fault.zig:44
$3 = 7
$4 = {1, 3, 5, 7}
ADDR:	1	3	5	7
```

gdb shows Zig's names (`fault.at`), **parameters with their values** (`i=7`), the **locals of `main`** (`arg`, `data`) and lets you evaluate expressions (`p *items.ptr@items.len` printed the slice's four items), and
`x/4dw &data` reads the same memory as raw words. What it does not always show is the line: `fault.main` has `at fault.zig:44` and `fault.at` has none:

<!-- expect: gdb -q -batch -ex 'set debuginfod enabled off' -ex 'catch signal SIGABRT' -ex run -ex 'frame function fault.at' -ex 'info line *$pc' --args zig-out/bin/fault index 2>&1 | grep -c 'No line number information' => 1 -->

(I did not find out why gdb found a line for the caller's frame and not for the callee's; Zig's trace and lldb both have both lines. When the line matters, ask a tool that has it.) The whole call chain, including
the panic machinery above your frame:

<!-- run: ./dbg.sh gdbbt -->
```text
$ ./dbg.sh gdbbt
#0 os.linux.x86_64.syscall4
#1 os.linux.sigprocmask
#2 posix.sigprocmask
#3 posix.raise
#4 process.abort
#5 debug.defaultPanic
#6 debug.panicExtra__func_28
#7 debug.FullPanic((function 'defaultPanic')).outOfBounds
#8 fault.at
#9 fault.main
#10 start.posixCallMainAndExit
#11 start._start
```

Frames 0 to 7 are the panic path (the signal, `abort`, `defaultPanic`, the bounds-check handler); your code starts at frame 8. **lldb** does the opposite:

<!-- run: ./dbg.sh lldb -->
```text
$ ./dbg.sh lldb
#8 fault`fault.at at fault.zig:9:17
#9 fault`fault.main at fault.zig:44:54
error: Could not find type system for language zig: TypeSystem for language zig doesn't exist
```

Every frame has a file, line and column, and `frame variable` or `p i` fails, because lldb 21.1.8 has no Zig language plugin. So the two debuggers are complementary, and the Zig panic trace is a third source:

```text
                  Zig's own trace   gdb 17.1                   lldb 21.1.8
  function names  yes               yes (fault.at)             yes
  source lines    every frame       some frames                every frame
  parameters      no                yes (i=7)                  no
  locals          no                yes (data = {1, 3, 5, 7})  no ("no type system for zig")
  can attach      no (prints once)  yes                        yes
```

Use the trace to find *where*, gdb to find *what the data was*, lldb when you need the line gdb lacks. (This table is a snapshot of these two versions and this Zig; the way to keep it true is to
repeat the experiment after an upgrade. `dbg.sh` is the experiment.)

## 29.6 Memory errors

Zig's allocators are the first line of defence. `std.heap.DebugAllocator` records a stack trace at every allocation and checks every free. A leak, found at `deinit`:

<!-- run: ./run_fault.sh debug leak -->
```text
$ ./run_fault.sh debug leak
error(DebugAllocator): memory address ADDR leaked:
fault.zig:76:28 in main
start.zig:827:30 in callMain
start.zig:248:5 in _start

deinit says leak
exit status 0
```

The first frame under *leaked* is the allocation (`fault.zig:76`, the `alloc(u8, 100)` call); the program also printed what `deinit()` returned, `.leak`, which a test can check.
A **use after free** is different: the default configuration returns freed memory to the system, so the later access is a plain segmentation fault at the freed address:

<!-- run: ./run_fault.sh debug uaf -->
```text
$ ./run_fault.sh debug uaf
Segmentation fault at address ADDR
fault.zig:63:53 in main
start.zig:827:30 in callMain
start.zig:248:5 in _start
killed by signal ABRT (6)
```

and a **double free** is a segfault too, on the second free's first write (the allocator poisons freed memory, and the memory is no longer there):

<!-- run: ./run_fault.sh debug doublefree -->
```text
$ ./run_fault.sh debug doublefree
Segmentation fault at address ADDR
Allocator.zig:475:5 in free__func_799
fault.zig:71:19 in main
start.zig:827:30 in callMain
start.zig:248:5 in _start
killed by signal ABRT (6)
```

That is an unhelpful message for a mistake the allocator could have named. The allocator's own source calls the remedy "a temporary debugging trick you can use to turn segfaults into more
helpful logged error messages": `never_unmap = true` keeps freed memory mapped and `retain_metadata = true` keeps what it knows about each allocation (the doc comments in
`lib/std/heap/debug_allocator.zig`, lines 129 to 138 of Zig 0.17.1). Scenario `doublefree_kept` uses both:

<!-- run: ./run_fault.sh debug doublefree_kept -->
```text
$ ./run_fault.sh debug doublefree_kept
error(DebugAllocator): Double free detected. Allocation:
fault.zig:85:34 in main
start.zig:827:30 in callMain
start.zig:248:5 in _start
 First free:
fault.zig:86:19 in main
start.zig:827:30 in callMain
start.zig:248:5 in _start
 Second free:
fault.zig:87:19 in main
start.zig:827:30 in callMain
start.zig:248:5 in _start

exit status 0
```

Three traces: the allocation, the first free and the second free. Note the last line: the program carried on and exited normally (status 0). The allocator *logged* the error, it did not abort: a
test that wants a failure must look at the log or use `std.testing.allocator`, which fails the test.

**valgrind.** It sees the access itself, whatever allocator produced the memory. With Zig 0.17.1 there is a trap: a default build uses the instructions of the build machine's CPU, and valgrind
cannot emulate some of them. The first attempt dies in Zig's own `memset`:

<!-- expect: valgrind -q ./out/safe/bin/fault uaf 2>&1 | grep -c 'signal 4 (SIGILL)' => 1 -->

`make` therefore builds `out/vg` with `-Dcpu=baseline` (plain x86-64), and then:

<!-- run: ./vg.sh uaf -->
```text
$ ./vg.sh uaf
==PID== Invalid read of size 4
==PID==    at fault.main (src/fault.zig:63)
```

valgrind found the invalid read and the exact line, but it says nothing about *what* the memory was ("not stack'd, malloc'd or (recently) free'd"), because Zig's allocators get their memory from `mmap`, not
`malloc`, and valgrind's heap tracking only knows `malloc`. So valgrind's leak report is useless for Zig allocators, and its invalid-access report is useful. Use the allocator's own reports for the
heap and valgrind (or the safe build's checks) for stray accesses.

## 29.7 Reaching a running program

For a program that is alive and stuck, you attach. On a default Ubuntu the first attempt fails, and it is worth understanding why (it will otherwise cost you an afternoon on a machine that is not yours).

<!-- run: ./attach.sh denied -->
```text
$ ./attach.sh denied
yama ptrace_scope: 1
gdb:    attach refused ("Could not attach to process", with a pointer to yama/ptrace_scope)
strace: attach refused (PTRACE_SEIZE: Operation not permitted)
```

The kernel's **Yama** security module (`kernel.yama.ptrace_scope = 1`, the value printed) allows a process to be traced only by its *parent*. gdb and strace are our siblings, not parents of the program, and they
are refused: gdb with a pointer to the setting, strace with `PTRACE_SEIZE: Operation not permitted`. There are three ways out. (1) Start the program under the debugger, which then is its parent. (2) Let the program opt in:
`prctl(PR_SET_PTRACER, PR_SET_PTRACER_ANY)`, which is what `stall` and `hang` do when the environment has `ATTACH=1` (a few lines at the top of each source; a real service would do it only in a
debug mode). (3) Lower the setting as root (`sysctl kernel.yama.ptrace_scope=0`): possible, not done here, and not a change to make on a machine you do not own. With the opt-in:

<!-- run: ./attach.sh allowed -->
```text
$ ./attach.sh allowed
yama ptrace_scope: 1
gdb:    attached
strace: attached
```

Without any attach, `/proc` already says much, because reading `stat` needs no permission. The state letter of a program that is not using the CPU is `S` (sleeping), `R` for one that is, and the directory
`/proc/PID/task/` has one entry per thread (`deadlock.sh` below prints both).

**A core dump of a process that is only asleep.** Normally a core file is written when a process crashes, but on this machine the kernel pipes crashes to a service rather than into the working directory
(and the shell's `ulimit -c` is a limit of 0), so the settings of *this* machine:

```text
$ cat /proc/sys/kernel/core_pattern; ulimit -c
|/usr/share/apport/apport -p%p -s%s -c%c -d%d -P%P -u%u -g%g -F%F -- %E
0
```

You can ask for a core from a live process with gdb's `gcore`, and read it later, when the process is gone. `core.sh` does exactly that for `stall block`:

<!-- run: ./core.sh -->
```text
$ ./core.sh
core file written: yes
#0 os.linux.x86_64.syscall3
#1 os.linux.read
#2 stall.main
#3 start.posixCallMainAndExit
#4 start._start
```

```text
  live process              gdb -p PID -ex "gcore FILE"            gdb -c FILE PROGRAM
  (asleep in read)   --->   writes memory + registers of    --->   the same stack, later,
                            every thread to FILE                    on any machine with the binary
```

The core keeps the memory and the registers of that moment, not the file descriptors: `rdi` of frame 0 says the descriptor was 0 (standard input), but whether it was a pipe or a terminal is lost unless you read
`/proc/PID/fd` before the process ends. The core file is only useful with the exact binary that made it (with its symbols), which is the same argument as for trace addresses in 29.4.

## 29.8 Tracing system calls, and the limits of ltrace

`strace` (Book 1, Chapter 22) shows every system call, and it needs no symbols at all. Scenario `ok` writes one line and exits; `index` crashes. Zig's standard error writer uses `writev` (not `write`), which is why the filter names it. The trace of the first:

<!-- run: ./strace_demo.sh ok -->
```text
$ ./strace_demo.sh ok
writev(2, [{iov_base="ok\n", iov_len=3}], 1) = 3
exit_group(0)                           = ?
+++ exited with 0 +++
```

and the last line of the trace of the second shows the end from the kernel's side: the process sent itself `SIGABRT` (an `abort`, which is what Zig's panic calls) and the kernel killed it (`strace -e trace=none` shows only the signal and the exit):

<!-- run: ./strace_demo.sh index -->
```text
$ ./strace_demo.sh index
+++ killed by SIGABRT (core dumped) +++
```

**ltrace** traces calls into *shared libraries*, and a Zig program without libc has none:

<!-- run: ltrace ./zig-out/bin/fault ok 2>&1 | head -1 | sed -E 's/[0-9]+/N/' -->
```text
$ ltrace ./zig-out/bin/fault ok 2>&1 | head -1 | sed -E 's/[0-9]+/N/'
Couldn't find .dynsym or .dynstr in "/proc/N/exe"
```

so `strace` is the tool here and `ltrace` is for the programs that link libc (Chapter 3 showed how). One more use of `strace`: to find which system call a hang is sitting in (29.9).

## 29.9 Concurrency: deadlocks, lost wake-ups and races

**A deadlock** with no CPU use. `stall deadlock` starts two threads that take two locks in opposite order; a barrier makes both hold their first lock before either asks for the second, so it
deadlocks every time. From outside, without reading the source:

<!-- run: ./deadlock.sh -->
```text
$ ./deadlock.sh
threads: 3
cpu state of each thread:  3 S
3 #0 os.linux.x86_64.syscall4
3 #1 os.linux.futex_4arg
1 #2 Thread.LinuxThreadImpl.join
2 #2 stall.Mutex.lock
1 #3 Thread.join
2 #3 stall.first_then_second
```

Three threads (main and two workers), all asleep. `thread apply all bt 4` prints every thread's stack, and the aggregate says it: **two threads** are inside `stall.Mutex.lock`, called from
`first_then_second`, and the main thread waits in `Thread.join`. Two threads blocked in `lock` and nobody running means each waits for a lock the other holds. The fix is a rule, the same lock order
everywhere; gdb's contribution was to show that no thread was making progress and where each waited.

**A data race** loses updates silently: two threads add to a counter without a lock. One run of `stall race` on this machine:

```text
$ ./zig-out/bin/stall race
race: updates were lost
```

It may say "no update was lost (this time)": a race that does not show is not a race that is absent. **ThreadSanitizer** finds the *race*, not its symptom. Zig builds with it when the module asks for it, which also
links libc (the sanitizer runtime needs it):

<!-- listing: build.zig:13-19 -->
```zig
        const mod = b.createModule(.{
            .root_source_file = b.path(b.fmt("src/{s}.zig", .{name})),
            .target = target,
            .optimize = optimize,
            .link_libc = tsan,
            .sanitize_thread = tsan,
        });
```

<!-- run: ./tsan.sh -->
```text
$ ./tsan.sh
  Location is global 'tsan_race.counter' of size 8
SUMMARY: ThreadSanitizer: data race tsan_race.zig:11 in tsan_race.worker
WARNING: ThreadSanitizer: data race (pid=N)
exit status 66
```

The report (shortened here to its stable lines: the full one has the stacks of both accesses and of the thread creation) names the variable, `tsan_race.counter`, and the line of the racing accesses (line 11 is `p.* += 1;`, a read and a write by different threads), and the process ends with exit status 66.
It reports on the *accesses*, so it finds the race on every run, including the runs where the counter came out right.

**A lost wake-up** is the third kind: the program waits for something that was never sent, so there is no crash and no CPU. That is the challenge of this chapter.

## 29.10 Debugging freestanding code under QEMU

A boot sector or a kernel has no operating system to give it a debugger, but the *emulator* can. QEMU has a built-in gdb server (Chapter 4 used it): started with `-S` it waits before the first instruction, `-gdb tcp::PORT` opens
the port, and gdb connects with `target remote`. The kernel of Chapter 18 deliberately provokes exceptions; this chapter's script waits for its page fault in the Zig dispatcher:

<!-- listing: sessions/qemu_pf.gdb -->
```text
# Stop in the kernel's Zig dispatcher when the page-fault scenario raises its exception (QEMU was started frozen with -S).
set pagination off
set confirm off
set debuginfod enabled off
file ../18-interrupts-and-exceptions/zig-out/bin/kernel
target remote 127.0.0.1:19971
hbreak isr.dispatch
continue
p frame.vector
p/x frame.error_code
info symbol frame.rip
p/x $cr2
```

```text
  gdb (host)  <-- target remote :19971 -->  QEMU gdb stub  --  the emulated CPU, registers, memory
                                                  |
                                       guest: Chapter 18's kernel, a page fault at 0x40000000
```

<!-- run: ./qemu_gdb.sh -->
```text
$ ./qemu_gdb.sh
Breakpoint 1, isr.dispatch (frame=ADDR) at isr.zig:120
$1 = 14
$2 = 0x0
trigger_pf + 4 in section .text
$3 = 0x40000000
```

The breakpoint is on a Zig function (`isr.dispatch`, with its file and line), and gdb reads the Zig variable `frame.vector` (14: the page fault), the error code, the symbol of the faulting address (`trigger_pf + 4`), and
the **control register `$cr2`**, 0x40000000, the address the kernel touched. Here gdb *does* know Zig's lines and locals, in a freestanding build with its own DWARF: how much a debugger shows depends on the program as much as on the language.

QEMU can also tell you what *it* saw. `-d int` writes a line for each exception to a file (`-D FILE`); `qemu_trace.py` boots the same kernel with it and prints the events next to the kernel's own report:

<!-- run: ./qemu_events.sh pf -->
```text
$ ./qemu_events.sh pf
QEMU saw: vector 0x0e error code 0x0000 cpl 0 cr2 0x40000000
guest said (serial): ['exception 14 (page fault) error=0 rip=100bb4 cs=8']
```

<!-- run: ./qemu_events.sh div0 -->
```text
$ ./qemu_events.sh div0
QEMU saw: vector 0x00 error code 0x0000 cpl 0
guest said (serial): ['exception 0 (divide error) error=0 rip=100e1d cs=8']
```

The emulator's view and the guest's report agree (vector 14 with error code 0 and CR2 0x40000000 for the page fault; vector 0 for the division). That agreement is a *test* of the guest's exception code: if
they ever disagree, the bug is in the guest's reading of its own frame, not in QEMU.

**Hardware and emulator differences.** The log is a feature of QEMU's own CPU emulation (TCG), not of the CPU: with hardware acceleration (KVM) the CPU takes the exception itself and QEMU never sees it.

<!-- run: ./kvm_check.sh -->
```text
$ ./kvm_check.sh
0
```

(The guest's own report is identical under both.) Other differences are more serious: Chapter 16 found that KVM adds an entry to the BIOS memory map; timing differs completely (an emulated timer can run
far slower or faster than the real one); and an emulator is more forgiving than hardware about things a real chip rejects (unaligned accesses, reserved bits, the order of device accesses). A boot program that works in
QEMU is evidence, not proof; the hardware's own manual (the Intel SDM, cached in `reference/manuals/`) decides what is allowed. I could not test on real hardware for this book.

## 29.11 Reproducing difficult failures

**Make it deterministic first.** A failure that happens "sometimes" is not yet a bug report. Record the inputs (the arguments, the environment, the files, the seeds), the build (compiler version, mode) and
the machine. The first goal is a command that fails every time; most of the work of debugging is making that command smaller.

**Shrink the input: delta debugging.** `crashy` expands `%N` escapes from a table of four names and does not check `N`. A 258-byte input makes it panic, and the cause is hidden among a lot of text. `ddmin.py` removes chunks of the input as
long as the failure remains, and tries smaller chunks when nothing more can go:

<!-- run: python3 -I ddmin.py big_input.txt -->
```text
$ python3 -I ddmin.py big_input.txt
original: 258 bytes
  down to 129 bytes
  down to 65 bytes
  down to 33 bytes
  down to 17 bytes
  down to 9 bytes
  down to 5 bytes
  down to 3 bytes
  down to 2 bytes
minimal: 2 bytes: b'%7'
test runs: 12
```

```text
  258 bytes  ->  129  ->  65  ->  33  ->  17  ->  9  ->  5  ->  3  ->  2 bytes      "%7"
  each step: remove one chunk; keep the smaller input if the program still fails
```

Twelve runs of the program instead of 258 hand edits, and the answer reads at a glance: a `%` followed by a digit of 4 or more.

**Find the change: `git bisect`.** When the failure appeared "sometime this month", bisect finds the first commit with it by testing a handful of commits, using a script that exits 0 for good and non-zero for bad. `bisect_demo.sh`
builds a throw-away repository of twelve commits in which commit 8 broke a calculation and lets `git bisect run` find it (the test script is the whole of the method):

<!-- run: ./bisect_demo.sh -->
```text
$ ./bisect_demo.sh
commits: 12; newest passes the test: no
commits tested by the bisect: 4
in this order: 06 09 08 07
first bad commit: step 08: speed up the loop
```

```text
  commits      1   2   3   4   5   6   7   8   9  10  11  12
  given     good                                         bad
  test 1                        good
  test 2                                     bad
  test 3                                 bad
  test 4                            good   <- 7 is good and 8 is bad: 8 is the first bad commit
```

Four tests found one commit in twelve (the tested commits are printed above in the order they ran: 6, 9, 8, 7), and a thousand commits take ten. Two cautions from running it: the commit it names may have a message that has nothing to do with the bug (the exercise below), and a bisect is only
as good as the test: a test that sometimes fails for another reason sends it down the wrong half. For failures that need *time travel* (record a failing run once, replay it as often as needed), the tool is `rr`;
it is not installed here and I did not run it.

## 29.12 A method

Whatever the tool, the order is the same. (1) **Name the failure** (29.1). (2) **Make it repeat** and keep the command. (3) **Shrink** the input, the program, the history. (4) **Form a hypothesis** that predicts something
you can look at, and look: one observation that could prove you wrong is worth ten that agree with you. (5) **Change one thing** and run again. (6) **Write the finding down** with the command that shows it: the same
investigation-log habit as in Book 2, and the reason every answer in this chapter comes with the command that produced it. (7) Turn the bug into a **test** so that it stays fixed.

## Guided exercises

Each has a solution in [`exercises/solutions/ch29/`](../../exercises/solutions/ch29/) and is re-run by `check_ch29.py`.

1. **Read a trace.** Run `./run_fault.sh debug overflow`. Which file, line and column fail, in which function, and what values explain it? (Open `src/fault.zig` only after you have an answer.)
2. **One bug, three builds.** For `divzero` and `unwrap`, how does each build mode end, and why does `divzero` differ from `unwrap` in ReleaseFast?
3. **Core of a sleeper.** Run `./core.sh`. In which system call was `stall block` asleep, and which function of the program called it? What is *not* in the core?
4. **Where was it leaked?** Run `./run_fault.sh debug leak`. Which source line allocated the memory that was never freed, and how does the allocator know?
5. **Bisect elsewhere.** Run `BUG_AT=5 ./bisect_demo.sh` and `BUG_AT=12 ./bisect_demo.sh`. How many commits does each test, and why does the commit it names have such an unhelpful message?
6. **Shrink it.** Run `python3 -I ddmin.py big_input.txt`. What is the minimal input, and what does it tell you about the bug in `crashy`?

## Independent challenge: the program that never finishes

`./zig-out/bin/hang` prints nothing and does not return. **Without reading `src/hang.zig`**, use only tools from this chapter to find out why, and write down what you saw and what you concluded in the form of
section 29.12. A hint of the kind of answer expected: how many threads are there, what is each doing, and which two numbers, read from a stack frame, explain the stall? Then (and only then) read the source,
fix it, and decide whether your fix is the best one. Solution: `challenge-diagnosis.md` and `challenge-fixed.zig`.

## Documentation exercise

`man 7 signal` lists the **default action** of every standard signal. Find the default action of `SIGSEGV`, `SIGABRT` and `SIGTERM`, predict the exit status a shell reports for a process that dies of each (a shell
reports 128 plus the signal number), and verify by starting `stall spin` and sending each signal. One of your predictions will be wrong for the Debug build: find out why, and find a build in which it is right.

## Summary

- Name the failure before the tool: crash, wrong answer, hang, leak. A hang at 0% CPU is a wait; at 100% a loop.
- Zig's safe build modes turn bugs into panics with stack traces; ReleaseFast does not, and then three of six bugs "worked". Test in the safe modes.
- Debug information is in every build by default. `llvm-symbolizer` turns addresses into lines when `addr2line` cannot; gdb shows Zig parameters and locals, lldb shows lines for every frame and no variables.
- `DebugAllocator` finds leaks and, with `never_unmap` and `retain_metadata`, names double frees; valgrind needs a baseline-CPU build and cannot see Zig's allocations.
- Yama refuses attaching to a program that is not your child: start it under the debugger or let it opt in; `/proc` and `gcore` work on a live process.
- ThreadSanitizer finds races whether or not they bite; thread backtraces find deadlocks; both start from "what is each thread doing?".
- QEMU's gdb stub and its `-d int` log debug freestanding code; neither proves the code works on hardware.
- Shrink the failure (delta debugging), find the change (`git bisect run`), and keep a command that reproduces it.

**What to carry forward.** The capstone projects fail in the ways of this chapter. A supervisor that restarts a crashing service needs a core or a trace to tell you why; a loader that jumps to a segfault needs gdb on its child; a boot program needs the QEMU stub. The habits (a
tidy, repeatable command, a recorded finding, a test) matter more than any single tool.
