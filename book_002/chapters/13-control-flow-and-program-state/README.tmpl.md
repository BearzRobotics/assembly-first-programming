# Chapter 13 — Control Flow and Program State

<!-- diagrams: 7 -->

**Prerequisites:** Book 2, Chapters 4 to 7 and 12 (reading disassembly, Ghidra, compiler output, data structures); from Book 1, [flags and jumps](../../../book_001/chapters/05-decisions-and-flags/README.md) (Chapter 5), [loops](../../../book_001/chapters/06-loops/README.md) (6), [functions and the stack](../../../book_001/chapters/09-functions/README.md) (9) and [debugging](../../../book_001/chapters/22-debugging/README.md) (22).

**By the end of this chapter you can:**
- Split a function into **basic blocks**, draw its control-flow graph, and read loops, branches, early exits and joins off it.
- Recognize a dispatch table, a jump table, a table-driven state machine and a `switch`-driven one.
- Recover a **state machine** from a program you only have as a binary, and check the recovered graph against a run and against the source.
- Read error-handling ladders, recursion, `setjmp`/`longjmp`, signal handlers, constructors and exit handlers, and callbacks.
- Say what a function does by turning its graph back into pseudocode, and prove it by running both.

Chapter 12 recovered the *things* a program keeps. This chapter recovers what it does *to* them, and in what order. Machine code has no `if`, `while` or `switch`; it has comparisons, conditional jumps and indirect jumps. Every structured idea is a shape that those make, and every shape has a recognizable form.

## 13.1 From instructions to a graph

A **basic block** is a run of instructions that is entered only at the top and left only at the bottom. A block ends at a jump (conditional or not) or a return, and a new block begins at every instruction that something jumps *to*. Draw each block as a box and each possible next block as an arrow, and you have the function's **control-flow graph** (CFG).

```text
        code:                                       graph:

   401000:  cmp  edi, 0
   401003:  jle  40100d              +--------------+   no     +----------------+
   401005:  mov  eax, 1       ====>  | cmp edi, 0   |--------->| mov eax, 1     |--+
   40100a:  jmp  401012              | jle 40100d   |          | jmp 401012     |  |
   40100d:  mov  eax, 0              +--------------+          +----------------+  |
   401012:  ret                             | yes                                   |
                                     +--------------+                              |
                                     | mov eax, 0   |                              |
                                     +--------------+                              |
                                            |                                      |
                                     +--------------------------------------------+
                                     | ret                (a join: two ways in)   |
                                     +--------------------+
```

Three shapes cover almost everything. A block with **two** exits is a decision (`if`, a loop test, a bounds check). A block with **two ways in** is a join (the end of an `if`, a loop head). A path that goes **back up** to an earlier block is a **loop**, and the jump that closes it is the *back edge*. The number of **decisions plus one** (every block with two exits adds one) is the function's *cyclomatic complexity*, a rough measure of how many independent paths there are, and so of how much there is to understand: a straight line has complexity 1. (The textbook formula, E − B + 2, assumes a single exit; with several `ret` blocks, count decisions.)

`cfg.py` in the chapter directory builds this graph from the disassembly of one address range (no symbols needed; it drops alignment padding and prints one line for each block). Everything below is made with it and with `show.sh`, which prints a range of the disassembly without the noise.

## 13.2 The lab

`samples/flow.c` has one control-flow idea in each function, and every function is `noinline`. Like Chapter 12's lab it is built twice: the stripped program is what you are given, the symbol build is the answer key.

{{run: out/flow}}

Ghidra finds the lab's own functions (the lines from `0x4012c2` on; `main` is not found, as in Chapter 12):

{{run: ../../tools/ghidra.sh out/flow functions | awk '$3 ~ /^FUN_/ && $1 >= "004012c2"'}}

## 13.3 Loops

Here is the first function, at `0x4012c2`:

{{run: ./show.sh out/flow 0x4012c2 0x4012f0}}

and its graph:

{{run: ./cfg.py out/flow 0x4012c2 0x4012f0}}

Read it in three steps. **The exits first**: two blocks end in `ret` (`4012e9` and `4012ea`); everything else leads towards them. **Then the back edge**: the block at `4012e0` jumps to `4012da`, and `4012d0` can reach `4012da` too, so `4012da` is the **loop head**, entered from above (the jump at `4012cc`) and from two places below. **Then the test**: the head tests the lowest bit of `edi` (`test dil, 1`): if it is zero the block at `4012d0` halves `edi` (`shr edi, 1`) and adds one to a counter in `eax`; if it is one the block at `4012e0` computes `3 * edi + 1` (`lea edi, [rdi+rdi*2+1]`) and adds one. The loop leaves when `edi` becomes 1 (`cmp edi, 1; je 4012e9`). This is the Collatz sequence, and `eax` counts steps: 27 takes 111, as the program printed.

```text
                 +--------------------+
   entry ------->| edi == 1 ?  (4012c2)|--- yes ---------------------------> ret 0   (4012ea)
                 +--------------------+
                          | no
                          v
                 +--------------------+
            +--->| edi odd ?  (4012da)|<-----------------------------+   <- the LOOP HEAD
            |    +--------------------+                              |
            |       | even            | odd                          |
            |       v                 v                              |
            |  +-----------+     +--------------+                    |
            |  | edi >>= 1 |     | edi = 3*edi+1|                    |
            |  | steps++   |     | steps++      |--------------------+   (back edge)
            |  | edi == 1? |     +--------------+
            |  +-----------+
            |     | no   | yes
            +-----+      v
                       ret steps (4012e9)
```

Two habits of an optimizing compiler show here. The loop is **rotated**: the test is at the bottom (`4012d5`: `cmp edi, 1`) and the code at the top jumps *into the middle* (`jmp 4012da`) the first time, so the common path costs one jump per pass instead of two. And a `while (n != 1)` loop that might not run at all is guarded by a separate test before the loop (`4012c2`: `cmp edi, 1; je`). When you see a conditional jump *backwards* you have found the loop; when you see an unconditional jump to a block in the *middle* of it, you have found where the first pass enters.

A loop with an early exit looks different. Here is the next function, at `0x4012f0`:

{{run: ./show.sh out/flow 0x4012f0 0x40131b}}

{{run: ./cfg.py out/flow 0x4012f0 0x40131b}}

The loop head `401300` has **two exits**: the test `js 40131a` leaves with a value (the index) when an element is negative (`test eax, eax`: the sign flag), and the compare at `401306` (`cmp rax, rdx; jne 401300`) is the loop condition (index against the count) that closes the back edge. The block at `401315` is `mov eax, -1; ret`: the "not found" result, reached when the guard `jle` (count not positive) skips the loop. A loop with two exits is **a search**: one exit for "found", one for "ran out".

## 13.4 Branches

A chain of `if`s becomes a chain of conditional jumps, and the compiler is free to turn short ones into arithmetic. The function at `0x40131b`:

{{run: ./show.sh out/flow 0x40131b 0x401336}}

{{run: ./cfg.py out/flow 0x40131b 0x401336}}

Three outcomes, but only two decisions and **no third branch**. `test edi, edi` sets the flags once and two jumps use them: `js` (negative: return -1) and `je` (zero: return 0, which is the value already in `eax`). For the positive case there is no jump at all: `cmp edi, 0x64; setg al; movzx eax, al; add eax, 1` computes `(x > 100) + 1` (1 or 2) as **arithmetic on a flag**. When you read a function by its graph and find fewer jumps than outcomes, look for `setcc`, `cmov` and `lea` doing the choosing (Chapter 7 listed them). The source was `x > 100 ? 2 : 1`.

## 13.5 Dispatch tables

When the choice is "which of N things to do" and N is not tiny, the compiler uses a **table of code addresses** and jumps through it. There are two kinds. The first is an array of function pointers that the *programmer* wrote. This is `run_op`, at `0x401336`:

{{run: ./show.sh out/flow 0x401336 0x401357}}

`cmp edi, 3; ja ...` is a **bounds check** (an unsigned compare: anything above 3 goes to the default, which returns `0xfffffc19`, that is -999); then `call QWORD PTR [rax*8+0x402160]` calls through an array of 8-byte pointers at `0x402160` indexed by the command. The index is the first argument and the value passed on is the second. Read the table (it is data in `.data.rel.ro`, so gdb can show it without running the program):

{{run: gdb -batch -iex "set debuginfod enabled off" -ex 'x/4a 0x402160' out/flow 2>&1}}

Four addresses, `0x401280` to `0x40128d`: four tiny functions. The symbol build names them (`nm`), and their code (a few instructions each) tells what they do:

{{run: nm out/flow-sym | grep -E ' op_'}}

{{run: ./show.sh out/flow 0x401280 0x401293}}

`op_add` adds 10, `op_mul` multiplies by 3 (`lea eax, [rdi+rdi*2]`), `op_neg` negates and `op_sq` squares: the output `15 15 -5 25 -999` for `run_op(0..3, 5)` and the out-of-range `9` follows.

The second kind of table is made by the compiler from a `switch`. Its signature is the pair *bounds check, then indexed indirect jump*. In a position-independent build the entries are not addresses but 4-byte **offsets from the table's start**, so the code does `movsxd rax, [table+rax*4]; add rax, table; jmp rax`. You will meet it in §13.7 and in the challenge. `switches.py` finds every such switch in a binary from the machine code alone:

{{run: ./switches.py out/vm 5}}

and `reltable.py` reads the table:

{{run: ./reltable.py out/vm 0x2030 10}}

Ten cases from the first byte of an opcode: the structure of an *interpreter*, which §13.15 uses.

## 13.6 A state machine in miniature

A **state machine** keeps a number that says where it is, and a rule for how the number changes with each input. There are two ways to write one in C, and the compiler's output is different enough to tell them apart. The lab has both, for the same job: reading `key=value;`.

The first is `switch (state)` inside a loop (`parse_switch`, at `0x401357`):

{{run: ./cfg.py out/flow 0x401357 0x4013d2}}

Eighteen blocks (ten independent paths: cyclomatic complexity 10: a loop and a chain of tests on the state and on the character), and the loop head compares the state against the small constants `1` and `2`. The decompiler gives the same picture in C, with the state as a local variable:

{{run: ../../tools/ghidra.sh out/flow decompile 0x401357}}

The second is **table-driven** (`parse_table`, at `0x4013d2`): the next state is *looked up* from a table indexed by (state, character class), and there is hardly any control flow left:

{{run: ./show.sh out/flow 0x4013d2 0x401452}}

The telling instruction is `movzx eax, BYTE PTR [rax+rax*4+0x402182]`: an index scaled by 5 (`rax+rax*4`) into a byte table at `0x402180`. **Five columns per row**: the row is the state, the column is the character class (the code before it classifies the character: `cmp cl, 0x19` for a letter, `cmp dl, 0x3d` for `=`, `lea ecx,[rdx-0x30]; cmp cl, 9` for a digit, `cmp dl, 0x3b` for `;`). The loop ends when the new state is above 2 (`cmp eax, 2; jg`), so the states 3 and above are final. The table is 15 bytes of data; read them with gdb:

{{run: gdb -batch -iex "set debuginfod enabled off" -ex 'x/15db 0x402180' out/flow 2>&1}}

Three rows of five: from state 0 only a letter (class 0) moves on, to state 1; from state 1 a letter stays at 1 and `=` (class 1) goes to 2; from state 2 a digit stays at 2 and `;` (class 3) goes to 3. Everything else goes to 4. That is the whole machine:

```text
                 letter                 '='                 digit (counted)
        +-------+      +-------+ ----------> +-------+ <-------+
  start | 0     | ---> | 1     |             | 2     |---------+
        +-------+      +-------+             +-------+
                         ^  |  letter           |  ';'
                         +--+                   v
                                             +-------+          +-------+
                                             | 3     |          | 4     |   every other (state, class) pair
                                             | DONE  |          |  BAD  |   goes to 4
                                             +-------+          +-------+
```

States 3 and 4 are named in the source (`ST_DONE`, `ST_BAD`); the binary has only the numbers, and `parse_table("abc=123;")` returns 3 (see the program's output) while `parse_switch("ab1=2;")` returns 4. A recovered table that does not reproduce those results is wrong. The same machine written with a `switch` is the CFG you saw; the table version makes the *data* carry the logic. In a table-driven machine the transitions are in the table and not in the code, so a reverse engineer's job is to read the table and the classifier, not the branches.

## 13.7 The case study: curl's transfer state machine

Every `curl` transfer is driven by a state machine with sixteen states: `INIT`, `SETUP`, `CONNECT`, ..., `PERFORMING`, `DONE`, `COMPLETED`, `MSGSENT` (feature 6 of the case study plan). The source has them as an enumeration in `lib/multihandle.h` and a `switch` in `multi_runsingle()`. You have the stripped program. Here is how to recover the machine from it, in five moves, and then how to check the answer.

**1. The labels.** A program that can print its own state names has them in its data: an array of string pointers, in enumeration order. Ghidra's cross-references from the strings `SETUP`, `PROTOCONNECT` and `PERFORMING` lead to one table of 16 pointers at `0xbd240`. `names.py` reads it:

{{run: ./names.py ../../case-study/out/stripped/src/curl 0xbd240 16}}

Sixteen names in order: now every state number has a label, and the program told us, not the source.

**2. The switch.** A state machine's heart is a switch on the state, so look for switches with **sixteen** cases. `switches.py` lists the jump-table switches of the whole program (there are dozens, from option parsing to error strings); two have 16 cases, and both read their index from the same place, `[rbx+8]` (the instruction before each `cmp`):

{{run: ./switches.py ../../case-study/out/stripped/src/curl 16 | grep " 16 cases"}}

**3. Where each state goes.** The table at `0xa1700` has 16 relative entries:

(Two functions switch on the state. The one at `0x37a52` is in a function of about a kilobyte, `Curl_multi_pollset`, which decides what to wait for in each state; the one at `0x3aab0` is in a function of five kilobytes, the dispatcher `multi_runsingle`. How do you tell which one moves the machine? Break on both and see which one fires in the order of a transfer: move 4. The table of the second one is the one to read.)

{{run: ./reltable.py ../../case-study/out/stripped/src/curl 0xa1700 16}}

States 1 (PENDING), 14 (COMPLETED) and 15 (MSGSENT) all go to the **same** address, `0x3ab00`: the source says "handles in these states should NOT be in this list": they are not handled here. The other thirteen each have their own block: the thirteen handlers of the state machine.

**4. Watch it run.** A static graph says what *can* happen; a run says what *does*. gdb stops at the `cmp eax, 0xf` of the switch (`0x3aab0` plus the load address `0x555555554000`) and prints `eax`, the state, each time. The same fetch of a small file from a throw-away local web server, as the sequence of states the switch dispatches on:

{{run: ./trace-states.sh '*0x55555558eab0' eax | uniq | tr '\n' ' '}}

(`trace-states.sh` starts the server, runs the stripped `curl` under gdb, and stops it.) The labels from move 1 turn the numbers into the story: `INIT SETUP CONNECT CONNECTING PROTOCONNECT DO DID PERFORMING DONE`. (A state can be dispatched several times in a row, while the program waits for the connection or for the data to arrive; how many times depends on timing, so the output above collapses repeats with `uniq`. This is the kind of detail that makes a trace unfit for pinning and a *path* the thing to record.) The sequence has no `COMPLETED` or `MSGSENT` because those states are *set* but not *dispatched*: the switch does nothing with them.

**5. Find who changes the state.** The switch *reads* the state, from the structure at `[rbx+8]` (the instruction before it, `mov eax, DWORD PTR [rbx+0x8]`). Something *writes* it. You do not have to find it by reading code: put a hardware watchpoint on those four bytes and let the program tell you (Chapter 9). `trace-writes.sh` does that, and prints each value written with the address of the instruction after the store:

{{run: ./trace-writes.sh '*0x55555558eab0'}}

Two things stand out. Ten of the eleven writes come from **one instruction**, `0x36d8d` (the load address `0x555555554000` removed): all state changes go through one small function. That is the **funnel**, a design the author chose so that every change can be logged and so that code can run on entry to certain states; reading the funnel (`0x36d40`) shows a table of function pointers indexed by the new state: four entries are non-null, the *entry actions* of `CONNECT`, `DID`, `DONE` and `COMPLETED`. The eleventh write, `14` from `0x3a67c`, is a different place that sets `COMPLETED` directly: the handle being removed after the transfer.

These are the **transitions**: `0 → 2 → 3 → 4 → 5 → 7 → 10 → 11 → 13 → 14 → 15`, that is `INIT → SETUP → CONNECT → CONNECTING → PROTOCONNECT → DO → DID → PERFORMING → DONE → COMPLETED → MSGSENT`.

**The answer key.** `source_graph.py` reads `lib/multi.c` and prints, for every state, the states its handler sets (the handlers are the functions the `switch` calls):

{{run: python3 source_graph.py ../../case-study/src/curl-8.23.0/lib/multi.c}}

Every transition observed in the run is in the source's list: `INIT → SETUP`, `SETUP → CONNECT`, `CONNECT → CONNECTING`, `CONNECTING → PROTOCONNECT`, `PROTOCONNECT → DO`, `DO → DID`, `DID → PERFORMING`, `PERFORMING → DONE`, `DONE → COMPLETED`, and `COMPLETED → MSGSENT` (set by `handle_completed`, one of the functions below the line). The run is a *path*; the source is the whole *graph*, with branches the run did not take: `CONNECT → PENDING` (waiting for a free connection), `PROTOCONNECT → PROTOCONNECTING` (the protocol has a second handshake), `DO → DOING` and `DOING_MORE` (a request that needs several steps), `PERFORMING → RATELIMITING` (a speed limit), `SETUP` again on a redirect. The graph, with the path of the run marked `=`:

```text
              +------+  =  +-------+  =  +---------+  =  +------------+  =  +--------------+
   (added) -> | INIT |====>| SETUP |====>| CONNECT |====>| CONNECTING |====>| PROTOCONNECT |
              +------+     +-------+     +---------+     +------------+     +--------------+
                              ^   ^         |  |                                  |   |
                  redirect    |   |  PENDING|  +--> (to PROTOCONNECT directly)    |   | PROTOCONNECTING
                  (from DO,   |   |  <------+                                     |   v
                  PERFORMING) |   |                                       +--------------+
                              |   |   +-------+ = +----------+ = +-------+  |  DO  = ====> DID
                              +---+---| DONE  |<==|PERFORMING|<==|  DID  |<=+-------+
                                      +-------+   +----------+   +-------+     |  DOING, DOING_MORE (not run)
                                        = |         ^   |                      v
                                          v         |   +--> RATELIMITING (not run, a speed limit)
                                   +-----------+ = +---------+
                                   | COMPLETED |==>| MSGSENT |
                                   +-----------+   +---------+
```

A failed transfer takes a different path. Pointing the same trace at a port where nothing is listening:

{{run: URL=closed ./trace-writes.sh '*0x55555558eab0'}}

`INIT → SETUP → CONNECT → CONNECTING`, then **`CONNECTING → COMPLETED`** (14) directly: the connect failed, so the transfer skips every state in between and completes with an error. That edge is not in the `CONNECTING` row of the source list above, because it is made by a helper (`is_finished`: *outside the handlers* in the answer key above) when the connection fails. A recovered graph is a hypothesis too: a second run found an edge that the first one could not.

> **What you recovered, and what you did not.** From the binary alone: the sixteen labels, the switch, thirteen handlers, the write funnel, the entry actions, and the path of every transfer you run. Not recovered: which edges *exist* but were not taken (the source tells us; for a program without source you would need more runs and a careful reading of each handler). Ghidra's automatic analysis does find the dispatcher as a function, but this recovery needed none of it: the machine code, a table of names and a debugger were enough, which is what you have when a decompiler is not at hand or cannot be trusted.

## 13.8 Error handling and cleanup

C has no exceptions, so error handling is control flow, and the favourite shape is the **cleanup ladder**: acquire resources in order, and on a failure *jump into the middle of a chain of releases* that undoes exactly what has been done so far. `load_first_line`, at `0x401452`:

{{run: ./show.sh out/flow 0x401452 0x401508}}

{{run: ./cfg.py out/flow 0x401452 0x401508}}

Follow the calls: `fopen` (`401120`), `malloc` (`4010f0`), `fgets` (`4010c0`), `strcspn`, `strlen`, then `strcpy`, then the *release* sequence at `4014c1`: `free` (`401040`) and `fclose` (`401090`), and the epilogue. Each failure sets a negative return code in `r12d` (`0xffffffff` = -1, `0xfffffffe` = -2, `0xfffffffd` = -3) and **jumps into the release chain at the right place** (the two failures that return -1 enter at different rungs):

```text
                                               4014c1             4014c9             4014d1
                                             +-----------+      +-----------+      +------------+
   success  (strcpy; r12d = 0)  ------------>|  free(buf)|----->| fclose(f) |----->| return     |
   too long (r12d = -3)  -------------------->|           |      |           |      | r12d       |
   fgets fails (r12d = -2)  ----------------->|           |      |           |      |            |
                                             +-----------+      |           |      |            |
   malloc fails (r12d = -1)  --------------------------------->  |           |      |            |
                                                                +-----------+      |            |
   fopen fails (r12d = -1)  -------------------------------------------------->    |            |
                                                                                   +------------+
```

The *shape* is a ladder of cleanup blocks that **fall through** into each other, entered from the rung that matches how far the function got: a failure after the allocation enters at the top (`free`, then `fclose`), a failure to allocate enters one rung down (`fclose` only), a failure to open enters at the bottom (just return). Whenever you see several jumps landing on a *chain* of blocks that end in one `ret`, you have found a ladder; and every rung is a resource: here `free(buf)` (the `malloc` result in `rbx`) and `fclose(f)` (`rbp`). The three return codes can be read off the graph without knowing the names, and the program's output confirms them (`-1 -3 0` for a missing file, a too-short buffer, and success).

## 13.9 Recursion and tail calls

A function that calls itself contains a `call` to **its own address**. The function at `0x401508` does so twice:

{{run: ./show.sh out/flow 0x401508 0x40153c}}

Two recursive calls (`call 401508` at `401524` and `40152f`), with arguments `n - 1` (`lea edi, [rdi-1]`) and `n - 2` (`lea edi, [rbx-2]`), and a base case `cmp edi, 1; jg`: the result of the first call is saved in `r14` across the second (it is callee-saved, Book 1 Chapter 9), and the two are added. That is the Fibonacci function. The **stack depth** shows in a debugger: the next function at `0x40153c`, the greatest common divisor, calls itself once as its last act (a *tail call*):

{{run: ./show.sh out/flow 0x40153c 0x40155c}}

At `-O1` this is a real `call 40153c` (at `401552`) followed by cleanup, one stack frame for every step of Euclid's algorithm. a breakpoint at the function's first instruction, which prints the two arguments each time (`gcd.gdb`), shows one call, and so one stack frame, for every step of the algorithm:

{{run: gdb -batch -iex "set debuginfod enabled off" -x gcd.gdb out/flow 2>&1 | grep ^gcd_rec}}

The pairs are Euclid's successive `(a, b)`: 84 mod 36 = 12, 36 mod 12 = 0. Three calls, three frames. (A backtrace would show them too, but this binary was built without unwind tables, so gdb's `bt` cannot walk it: it prints garbage frames. The method here, printing at the entry, does not depend on them.) Compile the same C at `-O2` and the compiler removes the recursion: a tail call needs no new frame, so it becomes a **jump back to the top**, and the function is a loop:

{{run: ./show.sh out/flow-o2 0x401992 0x4019b5}}

`div esi; mov eax, esi; test edx, edx; jne 4019a0` is the loop: no `call` and no stack growth. Recursion in the binary looks like recursion *or* like a loop, depending on the optimization level: when you reconstruct logic, say what it *does* (Euclid's algorithm), not which of the two it is written as.

## 13.10 `setjmp`, `longjmp` and signals

Two ways to leave a function without returning to its caller.

**`setjmp`/`longjmp`.** `parse_or_minus1` (`0x40155c`) starts by calling `_setjmp@plt` on a buffer at `0x404100` and testing the result:

{{run: ./show.sh out/flow 0x40155c 0x40160c}}

`call _setjmp@plt` returns *twice*: first with 0 (the instruction after it runs, `test eax, eax; jne 401602`: the zero path falls into the parsing loop) and again, with 1, when somebody calls `longjmp` on the same buffer. The place that does is `4015f3`: `mov esi, 1; mov edi, 0x404100; call __longjmp_chk@plt`, reached from a non-digit character. It is a "try" and "catch": the code at `401602` sets the result to -1 and returns. In a graph the `longjmp` call is a **block with no exit**: control never returns to the next instruction, it reappears *after the earlier `setjmp`*, which is why the only edge into `401602` is the second return of `_setjmp`.

**Signals.** A signal handler is a function that nobody calls: the kernel does. It is installed with `signal` or `sigaction`, so its address appears as an **argument**. In `main`: `mov esi, 0x401293; mov edi, 0xa; call signal@plt`. The second argument is the handler, the first is the signal number (10 is `SIGUSR1`). `ltrace` sees the same thing:

{{run: ltrace -e signal+raise out/flow 2>&1 >/dev/null | sed -E 's/ *= .*//; s/\(10, 0x[0-9a-f]+, 0, 0 <no return \.\.\.>/(10)/; s/<\.\.\. raise resumed> \)/raise returned/; /exited/d'}}

And the code at `0x401293` is a one-instruction handler, which stores its argument, the signal number, into a global that the main program reads afterwards (`signal 10`):

{{run: ./show.sh out/flow 0x401293 0x40129a}}

To find handlers in a binary you do not know: search for calls to `signal`, `sigaction` and `signalfd`, and read the constant passed as the handler. A handler's effect is *always* through shared state (a global, `volatile sig_atomic_t`), which is the subject of the next section.

## 13.11 Global state, initialization and cleanup

Not all state is in a structure that is passed around. The lab has a counter and a limit as globals, and two functions that run before and after `main`.

`counted_call` (`0x401627`) reads and writes two globals with RIP-relative addresses:

{{run: ./show.sh out/flow 0x401627 0x401648}}

`mov eax, [rip+0x2ab7] # 4040e4` loads a global at `0x4040e4` (`calls`) and compares it with another at `0x4040a0` (`limit`); if it is not below the limit the function returns -1; otherwise it increments the first and stores it back. **Which section a global lives in tells you its initial value**: `0x4040a0` is in `.data` (initialized), `0x4040e4` in `.bss` (zero-filled):

{{run: readelf -SW out/flow | grep -E ' \.(data|bss) '}}

`.data` starts at `0x404090` (20 bytes) and `.bss` at `0x4040c0`, so `0x4040a0`, the limit, is an initialized variable and `0x4040e4`, the counter, starts at zero. The limit's initial bytes are in the file: the source says 3.

{{run: gdb -batch -iex "set debuginfod enabled off" -ex 'x/dw 0x4040a0' out/flow 2>&1}}

The program printed `limit 4`, not 3: something changed it *before* `main` ran. That something is a **constructor**: a function whose address is in the `.init_array` section, which the C start-up code calls before `main`, and a **destructor** in `.fini_array`, called after `main` returns or `exit` is called:

{{run: readelf -x .init_array -x .fini_array out/flow}}

`.init_array` holds two addresses (little-endian quad words): `0x401260`, which is part of the compiler's start-up code, and `0x40160c`, the program's own constructor, eight bytes of code that add one to `limit`. `.fini_array` holds `0x401230` (the start-up code again) and `0x401614`, which prints `shut down`, which is why the program's last line is not from `main`. The symbol build confirms the names:

{{run: nm out/flow-sym | grep -E ' (frame_dummy|__do_global_dtors_aux|start_up|shut_down)$'}}

 And a **third** way to run code at exit is `atexit`: `main` starts with `mov edi, 0x40129f; call atexit`, registering the function at `0x40129f` (it prints `calls 4`). The order of the program's last two lines (`calls 4`, then `shut down`) is the rule: functions registered with `atexit` run first (last registered, first run), then `.fini_array`.

```text
   process start
        |
   [ _start ]  -->  [ .init_array: start_up() ]       limit: 3 -> 4
        |
   [ main(): atexit(report); signal(...); the work ]
        |
   [ atexit handler: report ]                          prints "calls 4"
        |
   [ .fini_array: shut_down ]                          prints "shut down"
        |
   process end
```

So a binary's control flow does not start at `main` and end at its `return`: **initialization and cleanup are control flow too**, and hiding code in a constructor or an exit handler is a classic way to make a program do something `main` does not show. Always read `.init_array`, `.fini_array` and the calls to `atexit` first (Chapter 3's `readelf` listing has them).

## 13.12 Callbacks

The last form of control flow is the **callback**: you pass the address of a function to someone else's code, which calls it when it chooses. `qsort` with its comparison function is the standard example. In `main`, the call is `qsort(v, 6, 4, by_value)`; the stripped binary gives it away, again as an *argument*:

{{run: ltrace -e qsort out/flow 2>&1 >/dev/null | grep qsort | sed -E 's/\(0x[0-9a-f]+,/(PTR,/; s/ *= .*//'}}

The fourth argument, `0x40129a`, is the comparison function: five bytes of code (`mov eax, [rdi]; sub eax, [rsi]; ret`), so the list is sorted ascending by subtracting. The pattern is always the same: **a function's address goes into an argument register or a table**, not into a `call`. When Ghidra shows a function with *no callers* and its address appears as a data reference or an immediate, it is a callback, a handler or an entry in a table. That is also why the state-machine functions of curl (Chapter 12) were "not found": they were reached only through pointers.

## 13.13 Reconstructing the logic

Putting a function back into words is a method:

1. **Blocks and edges** (`cfg.py`, or the Graph in Ghidra): mark the entries, the exits and the back edges. Count the decisions.
2. **Name the conditions**: for each conditional jump, write what it tests in terms of the arguments or the loaded fields (`edi == 1`, `[rdi] < esi`).
3. **Name the loops**: the head, the exit conditions, what changes on each pass (induction variable), what accumulates.
4. **Name the state**: values that survive across passes or calls (a register, a stack slot, a global), and who else reads and writes them (§13.11).
5. **Write pseudocode** in the order of the graph, then **run both** on inputs that reach every edge. A reconstruction that you have not run against the binary is a guess.

For `collatz_steps`: the graph has one loop (head `4012da`), two exits; the head tests the low bit; the body is `n = n&1 ? 3n+1 : n/2; steps++`; the loop ends at `n == 1`. Pseudocode: `steps = 0; while (n != 1) { if (n odd) n = 3n+1 else n = n/2; steps++ } return steps;` and `collatz_steps(27) = 111`.

## 13.14 Guided exercises

The solutions are in [`book_002/exercises/solutions/ch13/`](../../exercises/solutions/ch13/) (spoilers).

1. **A graph by hand.** From `cfg.py out/flow` for the function at `0x4012f0`, draw the graph, mark the loop head and the back edge, and compute the cyclomatic complexity by counting the decisions.
2. **The commands.** For `run_op`, list the four table entries and what each function does, and say what happens for a command of 4 and for one of `-1` (as an unsigned number).
3. **The table machine.** Read the 15 bytes of `next_state` and write the transition for each (state, class) pair; then trace `parse_table("a=1;")` by hand, state by state, and check it with the program.
4. **The ladder.** For `load_first_line`, say for each of the four failure points which resources have been acquired and which cleanup blocks run, and which return value each gives.
5. **The handler.** Without using the source, find the address of the signal handler installed by `main`, the signal number, and the global variable the handler writes.
6. **A refused connection.** Trace the states of a transfer to a closed port (use `URL=closed`), and check each edge against the source's list.

## 13.15 Independent challenge

`out/vm` is a stripped stack machine (position-independent, `-O2`; its source is `samples/vm.c`: do not read it yet). It takes a program as hexadecimal bytes in `argv[1]` and prints what it does. Recover its **instruction set**: for each opcode its number, whether it takes an operand byte, and what it does to the stack or the program counter. Start with `switches.py` and `reltable.py` (§13.5), then read each handler. Check your table by running programs you write by hand. Report the instruction set as a table and give three example programs with their output.

## 13.16 Documentation exercise

The System V ABI says which registers a called function may change (Chapter 4). Using that, explain from the disassembly of `fib` why `r14` and `rbx` are saved and restored but `rax` and `rdi` are not, and what would break if the function used `rdx` to hold the result of the first recursive call across the second one. Check your answer by writing that broken version in C (or by editing the assembly) and running it.

## 13.17 Summary

- A function is **blocks and edges**. A block with two exits is a decision, a block with two ways in is a join, and a back edge is a loop. Decisions plus one is the number of independent paths.
- Loops are **rotated** by the compiler (test at the bottom, a jump into the middle). A loop with two exits is a search. A chain of `if`s may be arithmetic on flags (`setcc`, `cmov`).
- A **dispatch table** is a bounds check and an indirect call or jump through an array; the entries are code addresses (or, in position-independent code, offsets). `switches.py` finds them in a whole binary.
- A **state machine** is a state variable plus a switch, or a table of next states. The labels often survive as strings; a hardware watchpoint on the state variable finds every writer; a run gives a path and the source (when there is one) gives the graph.
- **Cleanup ladders** are chains of blocks that fall through, entered at the rung that matches how far the function got. Recursion is a `call` to the function's own address, or, after a tail-call optimization, a loop. `setjmp`/`longjmp` is a function that returns twice and a call that does not return.
- Callbacks, signal handlers and exit handlers are functions whose address is an *argument* or a table entry, not a `call`. **Initialization and cleanup are control flow**: read `.init_array`, `.fini_array` and `atexit` first.
- Reconstruct logic as blocks, conditions, loops, state, pseudocode; then **run both**.

## 13.18 What to carry forward

- **Chapter 14** follows the control flow out of the program: the system calls and library calls it makes at each step, which `strace` and `ltrace` line up with the states you recovered.
- The recovered curl state machine is used again when the clean-room chapters write a *behavioral specification* of a transfer: the states, the transitions and the entry actions are the content of such a specification.
- **Chapter 16** and the Windows chapters meet the same shapes in PE files, including structured exception handling, which is control flow that the compiler hides in tables.
