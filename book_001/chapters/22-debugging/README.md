# Chapter 22 — Debugging Systematically

**Prerequisites:** Chapters 2 and 9 (the debugger, the stack), 5 and 6 (flags and invariants), 14 and 15 (memory and data structures), 16 (`strace` on files). The deliberately broken programs at the end of Chapters 2 to 16 are the raw material: this chapter turns what you did by feel into a method.

**By the end of this chapter you can:**
- Debug by **experiment**: observe, form a hypothesis, predict, test, and keep a log, instead of changing code and hoping.
- Choose the right first tool for a symptom: exit status, `strace`, a byte dump, the debugger.
- Use LLDB's **breakpoints** (by label, address, condition, and count), **watchpoints**, stepping, and command files, with the GDB equivalents.
- Read a **crash**: the signal, the fault address, the registers, and the faulting instruction, live or from a **core file**.
- **Shrink** a long failing input to the few lines or characters that matter.
- Make a program **check itself**: assertions, deliberate traps, and an invariant checker.
- Look back at every earlier bug and say what finally exposed it.

## 22.1 Debugging is an experiment

When a program misbehaves there is a tempting wrong method: change something that looks suspicious, run it again, and repeat until the symptom goes away. It sometimes works, and it teaches nothing: you cannot say *why* it works, the real bug may only have moved, and you may have added a second one. The method that works is the one from science.

1. **Reproduce it.** If you cannot make it fail on demand, you cannot know whether you fixed it. Write the exact command and input down.
2. **Observe** what actually happens, in as much detail as you can get: the output *bytes*, the exit status, the system calls.
3. **Form a hypothesis**: a specific, falsifiable statement about the cause. "The loop runs one time too many" is a hypothesis. "Something is wrong with the loop" is not.
4. **Predict.** If the hypothesis is true, something else *must* also be true, and you can check it: "then `rcx` is 6 when the load happens", "then the fourth store lands on `total`".
5. **Test the prediction** with the debugger or a small change. If it fails, the hypothesis was wrong, which is progress: cross it out.
6. **Fix, and re-run the original reproduction** (and the tests), then write down what the cause was.

A **debugging log** keeps you honest. It is a few lines of text per attempt. Here is the log for the broken ring buffer of Chapter 15 (`debugging/broken/15-ring-six`), reconstructed from what I actually did:

```text
Symptom:   e 1..e 6 all say "enqueued", but p prints  queue: 3 4 3 4 5 6
Reproduce: printf 'e 1\ne 2\ne 3\ne 4\ne 5\ne 6\np\n' | ./broken
Hypothesis 1: print is wrong (the queue is right).      Predict: x/6dw &slots shows 1 2 3 4 5 6.
  Test:  breakpoint on dequeue, x/6dw &slots -> 3 4 0 0 5 6.   REJECTED: the data itself is wrong.
Hypothesis 2: enqueue writes some slots twice and never writes slots 2 and 3.
  Predict: slot numbers computed for head+count = 0..5 repeat. Test: 0 1 2 3 4 5  AND 5  =  0 1 0 1 4 5.   CONFIRMED.
Cause:     the wrap-around is AND SLOTS-1, which is a remainder only when SLOTS is a power of two (6-1 = 0b101).
Fix:       compare and subtract.  Re-run reproduction: 1 2 3 4 5 6.  Tests pass.
```

Notice that the log never says "I changed this and it worked". Every entry is a claim that could have turned out false.

## 22.2 A first look, before the debugger

Often the cheapest observation is outside the debugger. Match the symptom to the tool:

| Symptom | First look | Tells you |
|---|---|---|
| Wrong output, or garbage on the screen | `./prog \| od -c` or `\| cat -A` | the exact **bytes**: control characters, missing or extra bytes, stray zeros (Chapters 2, 8) |
| It ends with no output, or the wrong exit status | `echo $?` | 0 is success; 139 = killed by signal 11 (`128 + 11`: SIGSEGV); 136 = SIGFPE; 133 = SIGTRAP; 124 = `timeout` ran out |
| "It should have printed/read/opened something" | `strace -o t.txt ./prog` | the **system calls** and their results: what the program really asked the kernel (Chapters 2, 21) |
| Linking or build problems | `nm`, `readelf -h`, the linker's own message | which symbols exist; the entry point (Chapter 24) |
| A file came out the wrong size or content | `ls -l`, `cmp a b`, `xxd` | where the first difference is (Chapter 21) |
| A result that is "mostly right" | compare with a model | a few lines of Python that compute the answer a different way (Chapters 13 and 15) |

Only when these point inside the program do you need the debugger. A habit worth building: **say the observation in words before touching a tool**. "The copy has 4096 bytes and the original 13" already narrows a search to the write.

## 22.3 LLDB in depth

Chapter 2 introduced `process launch --stop-at-entry`, `si`, `register read`, and `x`. This section is the working set, each command tested on this chapter's programs. The GDB equivalents are in the last column (Appendix E has both in full).

### Getting in, and running with input

```text
$ lldb ./deposit                          # load the program; nothing is running yet
(lldb) process launch --stop-at-entry     # start it, paused on its first instruction
(lldb) process launch -- arg1 arg2        # start it with command-line arguments (Chapter 10)
(lldb) process launch -i input.txt        # start it with standard input taken from a file
(lldb) kill                               # end the process (quit also does this)
```

### Breakpoints

| LLDB | GDB | Meaning |
|---|---|---|
| `breakpoint set -n deposit -K false` | `break deposit` | stop at a label. `-K false` stops LLDB from skipping ahead past what it takes for a function's prologue; always use it in assembly |
| `breakpoint set -a 0x401020` | `break *0x401020` | stop at an address |
| `breakpoint set -f deposit.asm -l 25` | `break deposit.asm:25` | stop at a source line (not reliable in code that came through `.include`: Appendix E) |
| `breakpoint set -n deposit -K false -c '$ecx == 2'` | `break deposit if $ecx == 2` | stop only when a condition holds |
| `breakpoint modify -i 6 1` | `ignore 1 6` | do not stop for the first six hits |
| `breakpoint list`, `breakpoint delete 1`, `breakpoint disable 1` | `info breakpoints`, `delete 1`, `disable 1` | manage them |
| `-G true -C 'p/d $ecx'` (options of `breakpoint set`) | `commands` ... `end` | on each hit, run a command and keep going: a **trace** |

A conditional breakpoint is a question asked of every pass of a loop. In `deposit`, which makes five deposits with `ecx` counting 5, 4, 3, 2, 1, stopping when `ecx == 2` leaves the program just before the fourth deposit:

<!-- expect: printf 'breakpoint set -n deposit -K false -c "$ecx == 2"\nprocess launch\np/d $ecx\nx/dw &balance\nbt\nkill\n' > /tmp/p22.lldb; lldb -b -s /tmp/p22.lldb ./deposit 2>&1 => (unsigned int) 2 -->
<!-- expect: printf 'breakpoint set -n deposit -K false -c "$ecx == 2"\nprocess launch\np/d $ecx\nx/dw &balance\nbt\nkill\n' > /tmp/p22.lldb; lldb -b -s /tmp/p22.lldb ./deposit 2>&1 => 0x00402000: 130 -->
<!-- expect: printf 'breakpoint set -n deposit -K false -c "$ecx == 2"\nprocess launch\np/d $ecx\nx/dw &balance\nbt\nkill\n' > /tmp/p22.lldb; lldb -b -s /tmp/p22.lldb ./deposit 2>&1 => frame #0: 0x0000000000401020 deposit`deposit at deposit.asm:25 -->
<!-- expect: printf 'breakpoint set -n deposit -K false -c "$ecx == 2"\nprocess launch\np/d $ecx\nx/dw &balance\nbt\nkill\n' > /tmp/p22.lldb; lldb -b -s /tmp/p22.lldb ./deposit 2>&1 => frame #1: 0x000000000040100f deposit`_start at deposit.asm:16 -->
```console
(lldb) breakpoint set -n deposit -K false -c "$ecx == 2"
(lldb) process launch
* thread #1, name = 'deposit', stop reason = breakpoint 1.1
    frame #0: 0x0000000000401020 deposit`deposit at deposit.asm:25
-> 25  	    add   [rip + balance], edi
(lldb) p/d $ecx
(unsigned int) 2
(lldb) x/dw &balance
0x00402000: 130
(lldb) bt
* frame #0: 0x0000000000401020 deposit`deposit at deposit.asm:25
  frame #1: 0x000000000040100f deposit`_start at deposit.asm:16
```

Three deposits have been made (100 → 130). `bt` is the **backtrace**: the chain of calls that led here (Chapter 9), innermost first; frame 1 is the `call` in `_start`.

### Stepping and looking

| LLDB | GDB | Does |
|---|---|---|
| `si` (`thread step-inst`) | `stepi` | execute one instruction, stepping *into* a `call` |
| `ni` (`thread step-inst-over`) | `nexti` | execute one instruction, stepping *over* a `call` |
| `thread step-out` | `finish` | run until the current function returns; shows where you land |
| `c` (`continue`) | `continue` | run until the next stop |
| `register read rax rcx` | `info registers rax rcx` | show registers (`register read` alone shows them all); `p/d $ecx` prints one |
| `x/6dw &slots` | `x/6dw &slots` | examine memory: count, format, unit (Chapter 3) |
| `disassemble -s $pc -c 3` | `x/3i $pc` | the next instructions (set `settings set target.x86-disassembly-flavor intel` for Intel syntax) |
| `image lookup -a $pc` | `info symbol $pc` | which symbol an address is in |
| `memory find -s "Bo" -c 1 -- START END` | `find START, END, "Bo"` | search memory for bytes |

### Watchpoints: "who changed this?"

A breakpoint asks *when the program reaches a place*. A **watchpoint** asks *when a place in memory changes*, without knowing where in the code that happens, using the CPU's debug registers (so it costs almost nothing). It is the right tool when a value changes and you do not know why. In `deposit`:

```console
(lldb) process launch --stop-at-entry
(lldb) watchpoint set expression -w write -s 4 -- &balance
Watchpoint created: Watchpoint 1: addr = 0x00402000 size = 4 state = enabled type = w
(lldb) c
Watchpoint 1 hit:
old value: 0x0000002c00000064
new value: 0x0000002c0000006e
* thread #1, name = 'deposit', stop reason = watchpoint 1
    frame #0: 0x0000000000401026 deposit`deposit at deposit.asm:26
   25  	    add   [rip + balance], edi
-> 26  	    ret
```

`-w write` means "stop on a write"; `-s 4` is the size in bytes; the expression is the **address** (`&balance`). Three things to read correctly:

- LLDB prints the **8 bytes** at the address as one number. The low four bytes (`0x64` = 100, then `0x6e` = 110, `0x78` = 120, ...) are `balance`; the upper four are whatever lies next in memory.
- A watchpoint stops *after* the instruction that wrote, so the arrow is on the **next** line: the writer is the line above (`add [rip + balance], edi`). `bt` tells you which caller made the deposit.
- You can make it conditional, exactly like a breakpoint: `watchpoint modify -c "*(int*)&balance == 130"` stops only when the balance becomes 130 (checked; the stop is in `deposit`, with `ecx = 3`).

(GDB: `watch *(int*)&balance`. Because the cast gives GDB a type, it prints the change plainly: `Old value = 100`, `New value = 110`.) A caution from Chapter 10's broken program: a watchpoint sees writes made by *the program's instructions*; it does **not** see bytes changed by the kernel while it services a system call such as `read`. If a variable changes and the watchpoint stays silent, look at the system calls that were handed a pointer near it.

### Command files: repeatable debugging

A list of debugger commands can live in a **file** and be replayed, which turns a manual session into a repeatable experiment (and something to put in a bug report):

```text
# ex1-watch-130.lldb
process launch --stop-at-entry
watchpoint set expression -w write -s 4 -- &balance
watchpoint modify -c "*(int*)&balance == 130"
continue
bt
register read ecx
x/dw &balance
kill
```

```console
$ lldb -b -s ex1-watch-130.lldb ./deposit
```

`-b` ("batch") runs the commands and exits; `-s FILE` takes them from a file. **Use `-s FILE`, not a string of `-o 'command'` options, whenever the program may crash**: after a stop caused by a *signal* (SIGSEGV, SIGFPE, SIGTRAP), LLDB's `-o` commands are silently skipped, and I lost output to that before finding out (Appendix E, surprise 4). LLDB can also run Python from a breakpoint (`script ...`); the challenge at the end of the chapter uses it for a trace.

## 22.4 Reading a crash, and a core file

A crash is not a mystery; the CPU and the kernel tell you almost everything. File: [`crash.asm`](crash.asm). It stores to a table through a pointer that points at nothing:

<!-- listing: crash.asm:13-15 -->
```gas
    mov   edi, 3                    # an index one past the end of a three-element table
    mov   rax, 0x7ffff0000000       # a pointer to nowhere (it should have been the address of `table`)
    mov   [rax + rdi*4], edi        # the store that faults: SIGSEGV
```

<!-- expect: ./crash >/dev/null 2>&1; echo $? => 139 -->
<!-- expect: ./trap >/dev/null 2>&1; echo $? => 133 -->
```console
$ ./crash ; echo $?
Segmentation fault
139
```

139 is 128 + 11: killed by signal 11, SIGSEGV (`man 7 signal`). In the debugger, five facts come straight out of the stop:

```console
(lldb) run
* thread #1, name = 'crash', stop reason = signal SIGSEGV: address not mapped to object (fault address=0x7ffff000000c)
    frame #0: 0x000000000040100f crash`_start at crash.asm:15
-> 15  	    mov   [rax + rdi*4], edi
(lldb) register read rax rdi
     rax = 0x00007ffff0000000
     rdi = 0x0000000000000003
```

1. **Which signal**: SIGSEGV, "address not mapped to object": the address is not in any mapping at all (a different message, "invalid permissions for mapped object", means mapped but not writable or not executable).
2. **The fault address**: `0x7ffff000000c`. That is `rax + rdi*4` = `0x7ffff0000000 + 3×4`: the arithmetic of the operand, done for you.
3. **The instruction**: the arrow, or `disassemble -s $pc -c 1`.
4. **The registers** it used: `rax` is a wild pointer, `rdi` is 3.
5. **How it got there**: `bt`.

From these the hypothesis writes itself: *`rax` should hold the address of `table`*. `lea rax, [rip + table]` fixes it, and an index of 3 must also become 2 (`exercises/solutions/ch22/ex2-crash-fixed.asm`).

**A core file** is a snapshot of the process at the moment it died, written by the kernel so you can examine the crash later, on another machine, or without rerunning. It is off by default: `ulimit -c unlimited` (in the shell that starts the program) allows it.

```console
$ (ulimit -c unlimited; ./crash)
Segmentation fault (core dumped)
$ ls core*
core.429281
$ lldb -b -c core.429281 ./crash -o bt -o 'register read rdi' -o 'disassemble -s $pc -c 1' -o 'x/dw &table'
* thread #1, name = 'crash', stop reason = SIGSEGV: address not mapped to object (fault address=0x7ffff000000c)
  * frame #0: 0x000000000040100f crash`_start at crash.asm:15
     rdi = 0x0000000000000003
->  0x40100f <+15>: movl   %edi, (%rax,%rdi,4)
0x00402000: 10
```

(`lldb -c CORE PROGRAM`; GDB: `gdb ./crash core.429281`. Here the file is named `core.PID`; where the file goes depends on `/proc/sys/kernel/core_pattern`, which on this machine is `core`. On a system with a crash-reporting service it may be a pipe to that service instead, and you look it up with `coredumpctl` or in `/var/crash`; see `man 5 core`.) A core file is **read-only history**: you can read registers, memory (the table's `10` is still there), and the backtrace, but you cannot step or continue. That is the point: the bug already happened, and you have its evidence. LLDB can also write one from a live process, `process save-core FILE`, which is useful to hand someone a stuck program's state.

> **Look it up.** `man 5 core` ([core(5)](https://man7.org/linux/man-pages/man5/core.5.html)): how core files are named and limited (`ulimit -c`, `core_pattern`). `man 7 signal` ([signal(7)](https://man7.org/linux/man-pages/man7/signal.7.html)): the default action of each signal and which ones dump core. The LLDB tutorial and command map: [tutorial](https://lldb.llvm.org/use/tutorial.html), [GDB-to-LLDB map](https://lldb.llvm.org/use/map.html).

## 22.5 Make the failing input small

A failure that needs 400 lines of input is hard to think about. The same failure with 4 lines usually explains itself. **Shrinking** (the technique has a name, *delta debugging*; its simple form is called `ddmin`) is mechanical: remove part of the input, run again, and keep the removal if the program still fails. Repeat until nothing more can be removed. File: [`shrink.py`](shrink.py):

```text
python3 -I shrink.py [--chars] PROGRAM MODEL INPUT_FILE
```

It runs `PROGRAM` and a `MODEL` (a Python script that computes what the output should be, as in Chapters 13 and 15) on the same input and treats "the outputs differ" as failure. It removes halves, then quarters, then single lines, and with `--chars` finally single characters of the last line. On the six-slot ring buffer of Chapter 15 it reduced a failing input of 400 random commands to four lines:

```console
$ python3 -I shrink.py ../../debugging/broken/15-ring-six/broken \
      ../../debugging/solutions/15-ring-six/model.py ring400.in
shrunk 400 lines to 4
e 61066
e 71968
e 11253
p
```

Three enqueues and a print: the third value overwrites the first. That is the whole bug in four lines, and it points straight at the slot arithmetic. (The numbers are random; the shape is stable, and `make test` checks it.) For the bracket checker of Chapter 15 with a bug I planted (Exercise 3), `--chars` shrank 500 random lines to the two characters `[]`:

```console
$ printf '[]\n' | ./brackets_with_bug
not balanced: ']' at position 2 does not match '{' from position 1
```

The shrunk input is also the best **regression test**: add it to the test suite, and the bug cannot come back unnoticed.

## 22.6 Make the program check itself

The best time to find a bug is the moment the data first goes wrong, not millions of instructions later when the wrong data causes a crash. Programs can be built to notice.

**Assertions.** An assertion is a statement the programmer believes is always true, checked while the program runs. In assembly it is a compare, a conditional jump, and a call or trap on failure. The Chapter 4 and 5 test programs (`wide.asm`, `shifts.asm`) did this: each check set `edi` to its number, compared, and jumped to `fail`, which exited with that number.

**Traps on purpose.** Two instructions exist to stop a program deliberately. File: [`trap.asm`](trap.asm).

| Instruction | Encoding | Result |
|---|---|---|
| `int3` | one byte, `0xCC` | raises **SIGTRAP**. A debugger stops there as if at a breakpoint; run bare, the program dies with exit status 133 |
| `ud2` | two bytes, `0F 0B` | the architecturally **guaranteed invalid instruction**: **SIGILL**, exit status 132. Compilers put it after code that must never be reached |

```console
$ ./trap ; echo $?
Trace/breakpoint trap
133
$ ./trap x ; echo $?
Illegal instruction
132
```

`int3` is a breakpoint you wrote *in the source*. It is how a program says "if we ever get here, a human with a debugger should look". `ud2` says "this cannot happen". Both are what C's `assert` and Rust's `unreachable!` compile down to on this machine.

**Invariants.** In Chapter 6 an *invariant* was something true at the top of every pass of a loop. A program has invariants too: statements about its data that are true every time the program is idle. For the OSE character manager: every name is 1 to 32 printable characters; every class is 0 to 3; every level is 1 to 14; every ability score is 3 to 18; `hp` never exceeds `hp_max`; the current-character index names a real character. A function that checks them all is cheap to write and powerful, because it turns "something corrupted a record, sometime" into "this keystroke corrupted this record".

## 22.7 OSE milestone: a debug build with invariant checks

Directory: [`projects/ose-character-manager/ch22-invariants/`](../../projects/ose-character-manager/ch22-invariants/)

The program is Chapter 21's, plus [`debugcheck.inc`](../../projects/ose-character-manager/ch22-invariants/debugcheck.inc) and one `.ifdef`:

```gas
.L_start_main_loop:
.ifdef DEBUG
    call  check_party               # a debug build: stop the moment any invariant is false
.endif
    say   menu
```

`make character_debug` assembles the same source with `--defsym DEBUG=1`, and the party is checked before **every** menu prompt. The normal build contains no checking code at all (it costs time, and a shipped program should not stop for the user over a check). If an invariant is false, `check_party` names the problem and the character on **standard error** and exits with status **70** (`EX_SOFTWARE`, "internal error"). Building with `DEBUG=2` adds an `int3` first, so under a debugger the program stops with every register intact at the moment of detection.

To see the checks work, `make character_corrupt` builds the debug version with `--defsym CORRUPT=1`, which plants a bug in the "edit an ability score" action: it sets the current character's level to 0 afterwards. The test sends exactly the keystrokes that trigger it:

<!-- expect: cd ../../projects/ose-character-manager/ch22-invariants && make -s character_corrupt >/dev/null 2>&1 && printf '2\n1\n10\n8\nq\n' | ./character_corrupt 2>&1; echo status $? => INVARIANT VIOLATED: level (character 1) -->
<!-- expect: cd ../../projects/ose-character-manager/ch22-invariants && make -s character_corrupt >/dev/null 2>&1 && printf '2\n1\n10\n8\nq\n' | ./character_corrupt 2>&1; echo status $? => status 70 -->
<!-- expect: ls ../../projects/ose-character-manager/ch22-invariants/tests/*.in | wc -l => 27 -->
```console
$ printf '2\n1\n10\n8\nq\n' | ./character_corrupt ; echo $?
...
Ability (1=STR 2=INT 3=WIS 4=DEX 5=CON 6=CHA): New score (3-18): Updated.
INVARIANT VIOLATED: level (character 1)
70
```

The program is stopped at the first prompt after the damage, with the message, instead of showing a wrong sheet or crashing later. `make test` checks three things: the debug build gives **identical output on all 27 session tests**, so a correct program never trips a check; the planted bug is caught with exit status 70 and the right message; and the message names the right character when the second one is the current one. The earlier tests (the bad-file corpus, the 600 random parties, the save path) still pass; altogether 60 checks.

## 22.8 Revisiting the earlier bugs

Every chapter from 2 to 16 ended with a deliberately broken program and a spoiler-marked solution in `debugging/solutions/`. Here is what finally exposed each one. Use the table in two ways: to recall a technique, and as a quiz (cover the right column and say which first look you would try).

| Program | Symptom | What exposed it |
|---|---|---|
| `02-wrong-length` | extra bytes after the greeting | `od -c` showed 6 extra bytes; the count (`equ 20`) was typed in |
| `02-int80-wrong-table` | no output, exit status 0 | `strace`: the 32-bit mode message and no `write` |
| `03-average` | average is 22, not 150 | step over the `add`, read the flags (`CF` set) and `al` (44) |
| `04-division` | `Floating point exception` | SIGFPE stop, the faulting `div`, `edx` = 11, not 0 |
| `05-stale-flags` | wrong branch taken | read the flags register before and after the `add` between `cmp` and `jae` |
| `06-off-by-one` | wrong total | breakpoint with an **ignore count**, `rcx` = 6 |
| `07-forgot-base` | wrong lookup | `x/16db` on the table, then work out the index |
| `08-raw-digits` | unreadable output | `od -c` and `cat -A`: the bytes were 4, 2, 7, not `'4'`, `'2'`, `'7'` |
| `09-clobbered-register` | loop ends early | breakpoint, **step over** the call, `ebx` changed |
| `09-unbalanced-stack` | SIGSEGV at address 5 | `rip` = 0x5: a return address was the pushed value |
| `10-overflow` | the level changes | `x/10xb &name`; a **watchpoint stays silent** (the kernel wrote the byte) |
| `11-no-seed` | never finishes | `x/gx &rng_state` = 0, `thread step-out` and `eax` = 0 |
| `12-wrong-stride` | only the first record is right | **memory search** for the second name |
| `13-binary-loops` | one search never ends | a **breakpoint that prints** `lo` and `hi` and continues |
| `14-stale-pointer` | SIGSEGV after a resize | fault address vs the new block's address |
| `15-ring-six` | queue shows wrong numbers | `x/6dw &slots`; and now `shrink.py` finds a 4-line case |
| `21-copy-too-much` | the copy is the wrong size | `strace`: `read` returned 13, `write` was given 4096 |
| `22-total-changes` | a total changes by itself | a **watchpoint** (§22.9) |
| `24-forgot-global` | link fails | the linker's `undefined reference` and `nm` |
| `24-misspelled-start` | crash at start | the one-line linker warning, `readelf -h` entry point |

Two patterns stand out. First, **half of these were solved without stepping at all**: looking at bytes, exit statuses, or system calls found them. Second, the ones that needed the debugger needed a *specific* feature, and that feature was the cheapest way to answer one precise question: "what is in this register at that moment?" (breakpoint), "who changed this?" (watchpoint), "where did this instruction come from?" (backtrace), "what did the program look like when it died?" (core file).

## 22.9 Guided exercises

1. **A conditional watchpoint.** Using the command file `ex1-watch-130.lldb` as a model, make the debugger stop the first time the balance in `deposit` reaches 130, and report `ecx` and the line. Then do it with a conditional *breakpoint* instead (§22.3) and compare what each shows. What is the difference in *when* they stop?
2. **Read the crash.** Run `crash` with a core file allowed and open the core in LLDB. Without rerunning the program, answer: which instruction faulted, what was the fault address, and which register holds the bad pointer? Then fix the program (two things are wrong).
3. **Shrink a bug.** `exercises/solutions/ch22/ex3-brackets-bug.asm` is Chapter 15's bracket checker with a bug I planted, but hidden: write it to a scratch directory, build it, generate random input with `fuzz_brackets.py` from Chapter 15, and use `shrink.py --chars` against `model_brackets.py` to find the smallest failing input. State the hypothesis it suggests, then find the line (the source is the answer key; try not to read the planted comment first).
4. **Write a log.** Take any broken program from an earlier chapter that you solved before reading its solution, and write its debugging log in the format of §22.1: symptom, reproduction, at least two hypotheses (the rejected one too), the predictions, the tests, and the cause.

## 22.10 Independent challenge

**A trace in a file.** Chapter 13's `debugging/broken/13-binary-loops` never finishes when the target is missing. Write an **LLDB command file** that prints `lo` and `hi` (`ecx` and `r9d`) each time the search loop goes round, and keeps going, without any manual typing. (Hint: `breakpoint set -n binary_search_again -K false`, then `breakpoint command add` with a `script` line that reads the registers, and a final `continue`.) Run it so that the infinite loop is cut off: `timeout 5 lldb -b -s trace.lldb ./broken | head`. The output should make the stuck pair `lo=3 hi=4` obvious.

## 22.11 Broken program

[`debugging/broken/22-total-changes/`](../../debugging/broken/22-total-changes/) prints `total before reset: 30` and `total after reset:  0`. Nothing is supposed to change `total` between the lines. Do not read the code first. Write a debugging log: use a **watchpoint** to find which instruction changes `total`, and which value the index register had at that moment. Then explain the root cause and fix it.

## 22.12 Documentation exercise

1. `man 7 signal`: the table of standard signals. What are the numbers of SIGSEGV, SIGFPE, SIGILL, and SIGTRAP on x86-64, and what is each one's default action (including whether it dumps core)? How does that give 139 for a segmentation fault?
2. `man 5 core`: what do `ulimit -c` and `/proc/sys/kernel/core_pattern` control? What does the manual say about a `core_pattern` that begins with `|`?
3. In LLDB, `help watchpoint set expression` and `help breakpoint set`: find the options for the watched size, for read versus write, and for the "auto-continue" (`-G`) and "command" (`-C`) options used in this chapter.
4. The Intel manual, Vol. 2: find the entries `INT n/INTO/INT3/INT1—Call to Interrupt Procedure` and `UD—Undefined Instruction`. What opcode byte(s) do `INT3` and `UD2` have, and what does the `UD` description say about its opcodes? (Chapter 23 shows how to read an entry.)

## 22.13 Summary

- Debugging is an **experiment**: reproduce, observe, hypothesize, predict, test, fix, record. A log keeps you honest and teaches you.
- Look **outside** the debugger first: bytes (`od -c`), exit status (128 + signal number), system calls (`strace`), file contents (`cmp`, `xxd`), and a model program for comparison.
- A **breakpoint** asks "what is the state when the program gets here?" (conditions, ignore counts, and auto-continue make it a question about the 40th pass). A **watchpoint** asks "who changed this?" and stops after the write. A **backtrace** shows how the program got there.
- A crash tells you the **signal, fault address, instruction, and registers**. A **core file** keeps that evidence after the process is gone.
- **Shrink** a failing input mechanically; the small case is both the best clue and the best regression test.
- Make programs check themselves: **assertions**, `int3` and `ud2`, and **invariant checks** in a debug build.
- Put debugger commands in a **file** (`lldb -b -s`), especially when the program might crash.

## 22.14 Transfer

*Checked:* the code and results below come from the `ch22` files in [`reference/language-checks/`](../../../reference/language-checks/) (rerun with `make ch22`); tested with GCC 15.2, rustc 1.99.1, Zig 0.17.1, Python 3.14.4.

**C** has `assert`, whose failure names the file, line, function, and the failed condition: `Assertion 'which != 0 && "an invariant that does not hold"' failed.`, then aborts (SIGABRT, with a core file if allowed). Compiled with `-fsanitize=address,undefined`, `table[3] = 99` on a three-element array was caught at the write: `ERROR: AddressSanitizer: stack-buffer-overflow ... WRITE of size 4 ... located in stack of thread T0 at offset 76`, with the line number. That is the invariant checker of §22.7, inserted by the compiler. (AddressSanitizer's debug build is ordinary C code; its checks are compiled in, like `DEBUG=1`.)

**Rust** checks in a debug build and panics with a message, the location, and a backtrace on request: `index out of bounds: the len is 3 but the index is 3`; `attempt to add with overflow` for `u32::MAX + 1` (the check is *compiled out* in a `-O` build, as ours is in a normal build); `RUST_BACKTRACE=1` adds `stack backtrace:` with `ch22_bugs::main`; and `debug_assert!` prints its message only in debug builds. A Rust panic is an *unwinding* exit with a message, not a SIGSEGV: the language prevents the wild store that `crash.asm` makes.

**Python** reports an uncaught bug as a **traceback** naming the file and line (`IndexError: list index out of range`). A real crash, which Python code should never cause but a C extension can (`ctypes.string_at(0)` here), is caught by `faulthandler`: with `python3 -X faulthandler` it printed `Fatal Python error: Segmentation fault` and the Python call stack. That is `bt` for an interpreter.

**Zig** checks bounds and overflow in Debug builds and prints a stack trace: `panic: index out of bounds: index 3, len 3`, the source line with a caret under the offending expression, and the frames above it. In its release modes the checks go away, with the same trade-off as `DEBUG`.

The pattern across languages: *a program that fails loudly, close to the cause, is easier to debug than one that fails quietly, far away.* Languages differ in how many checks are always on (Python, almost all), on in debug builds (Rust, Zig), on request (C's sanitizers, `assert`), or are left to you (assembly). The method of §22.1 is the same in all of them.

**OSE milestone:** a debug build checks the party's invariants before every prompt and names the first violation (exit status 70); the normal build is unchanged; and 60 checks pass, including a planted bug that the checker catches.
