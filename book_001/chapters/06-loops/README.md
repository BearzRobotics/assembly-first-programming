# Chapter 6 — Loops and the Main Loop

**Prerequisites:** Chapter 5 (flags, `cmp`, conditional jumps).

**By the end of this chapter you can:**
- Write a counted loop two ways (count up with `cmp`, count down with `dec`/`jnz`).
- State a loop invariant and use it to check a loop by hand.
- Step through a loop in the debugger and diagnose an off-by-one error.
- Explain what a program's *main loop* is, and build a menu around one.
- Read from standard input with the `read` system call and recognize end of input.

## 6.1 A loop is a jump backward

> **Cheat sheet.** Appendix B §B.5 (the two standard loop idioms).

A **loop** repeats instructions by jumping back to an earlier label while some condition holds. Chapter 4 added six scores with six nearly identical instruction pairs. As a loop:

File: [`sumloop.asm`](sumloop.asm)

<!-- listing: sumloop.asm:12-19 -->
```gas
    xor   eax, eax                  # total = 0
    xor   ecx, ecx                  # index = 0
.L_start_next:
    movzx edx, byte ptr [scores + rcx] # edx = scores[index]
    add   eax, edx                  # total += scores[index]
    inc   ecx                       # index += 1
    cmp   ecx, 6
    jb    .L_start_next             # repeat while index < 6
```

<!-- run: ./sumloop; echo $? -->
```console
$ make && ./sumloop; echo $?
71
```

`[scores + rcx]` means "the byte `rcx` positions after the start of `scores`". That is *indexing*; Chapter 7 treats arrays properly. (Addresses use the full 64-bit register, `rcx`, even though we count in `ecx`. Writing `ecx` clears the top half of `rcx`, so they agree.)

A loop has four parts: **initialize** (`xor` the total and index), **body** (load and add), **update** (`inc`), and **test** (`cmp`/`jb`).

### Counting down

Often cleaner: count *down* to zero, because `dec` already sets `ZF` when it reaches zero, so no `cmp` is needed:

```gas
    mov   ecx, 6
.L_next:
# MANUAL: ...
    ...                              # use ecx as "how many are left"
    dec   ecx
    jnz   .L_next                   # repeat until ecx is 0
```

## 6.2 Loop invariants

An **invariant** is a statement that is true every time execution reaches the top of the loop. For `sumloop`:

> At `.next`, `eax` equals the sum of the first `ecx` scores.

It is true at the start (`ecx = 0`, empty sum is 0). If it holds at the top and the body runs once, it holds again (one more score added, `ecx` one larger). When the loop ends, `ecx = 6`, so `eax` is the sum of all six. That is a proof the loop is right, in three sentences. The debugger lets you watch it hold. Stop at the top of the loop body (`breakpoint set -f sumloop.asm -l 15`, the `movzx`) and look at the two registers each time round; `c` (`continue`) runs on to the next stop:

```console
(lldb) breakpoint set -f sumloop.asm -l 15
(lldb) run
(lldb) register read rax rcx
     rax = 0x0000000000000000
     rcx = 0x0000000000000000
(lldb) c
(lldb) register read rax rcx
     rax = 0x000000000000000a
     rcx = 0x0000000000000001
(lldb) c
(lldb) register read rax rcx
     rax = 0x0000000000000016
     rcx = 0x0000000000000002
```

0 = sum of no scores; 10 = sum of one score; 22 = 10 + 12. Writing invariants for your loops, even informally, is the best bug-prevention habit in this book.

## 6.3 Boundaries and off-by-one errors

The most common loop bug is running one time too many or too few. Be precise about the test:

- `cmp ecx, 6` / `jb .next` runs for `ecx` = 0…5 → 6 passes. ✔
- `cmp ecx, 6` / `jbe .next` runs for `ecx` = 0…6 → 7 passes. ✘

Always check the **first** and **last** iteration by hand. See §6.9.

<!-- expect: make -s lldb.out; cat lldb.out => rax = 0x0000000000000000 -->
<!-- expect: make -s lldb.out; cat lldb.out => rax = 0x000000000000000a -->
<!-- expect: make -s lldb.out; cat lldb.out => rax = 0x0000000000000016 -->
<!-- expect: make -s lldb.out; cat lldb.out => rcx = 0x0000000000000001 -->
<!-- expect: make -s lldb.out; cat lldb.out => rcx = 0x0000000000000002 -->
<!-- expect: make -s -C ../../projects/ose-character-manager/ch06-menu >/dev/null; printf '1\n2\nx\n\nquit now\n' | ../../projects/ose-character-manager/ch06-menu/menu => Unknown choice. -->
<!-- expect: make -s -C ../../projects/ose-character-manager/ch06-menu >/dev/null; ../../projects/ose-character-manager/ch06-menu/menu < /dev/null => Goodbye. -->

## 6.4 The main loop

Almost every interactive program has the same shape:

```text
        +--------------------+
        |   initialize       |
        +---------+----------+
                  v
        +--------------------+  <------------+
        |   show something   |               |
        |   wait for input   |               |
        |   handle the input |---- repeat ---+
        +---------+----------+
                  | quit / end of input
                  v
        +--------------------+
        |   clean up, exit   |
        +--------------------+
```

This is the **main loop** (also called the *event loop* or *REPL* for text interfaces). A game redraws and reads the controller; a web server accepts a request and replies; a text editor waits for a key. Everything the program does between starting and exiting happens inside this loop (or before and after it). Our character manager gets one now.

### Plan before you code

A program with a loop and several choices is easier to write if you first describe what it does in plain words, then refine the description until each line is one or two instructions. This is called **pseudocode** and **successive refinement**; it is not a language, just notes to yourself. The menu's first draft:

```text
repeat:
    show the menu
    get the user's choice
    do what the choice says
until the user quits
```

That is the picture above in words. Now refine each line, asking "what exactly does that mean?" and "what could go wrong?":

```text
repeat:
    show the menu
    read a line                       <- what if there is no more input?  quit.
    the choice is its first character
    throw away the rest of the line   <- or the next read sees leftovers
    compare the choice with '1', '2', ... 'q'
        '1' : show the sheet
        '2' : show the modifier
        'q' : leave the loop
        anything else : say so, and go around again
until the loop is left
```

Each added line answered a question that would otherwise have been a bug: the end-of-input case, and the leftover characters that the inner `.discard` loop removes. Refinement stops when every line is something you already know how to write in assembly (a `read` call, a compare and a jump, a call). Then you translate, a few lines at a time, and test each piece before adding the next, the way the loop invariant above was checked on the first and last iteration. The surprises you meet ("whoops, I forgot the newline") go back into the plan so the notes and the program agree. The same habit works for every program in this book, and in any language.

## 6.5 New pieces for the menu

> **Cheat sheet.** Appendix D §D.1 and §D.2 (`read` and the other system calls) and Appendix B §B.8 (macros, `resb`).

> **Look it up: `read`.** `man 2 read` ([read(2)](https://man7.org/linux/man-pages/man2/read.2.html)): the arguments, the return value, and why zero means end of file. The number 0 comes from `grep -w __NR_read /usr/include/x86_64-linux-gnu/asm/unistd_64.h`. Register assignment is in `man 2 syscall`, as in Chapter 2.

**Reading input.** `read` is system call number 0: `read(fd, buffer, count)`. File descriptor 0 is standard input.

| Register | Value |
|---|---|
| `rax` | 0 (the `read` call) |
| `rdi` | 0 (standard input) |
| `rsi` | address of the buffer |
| `rdx` | maximum bytes to read |

It returns in `rax` the number of bytes read, `0` at **end of input** (you can type Ctrl-D in a terminal to cause this, or a file or pipe can run out), or a negative number on error. A program must check this; ignoring it can loop forever.

> **Look it up.** `.skip` (reserve bytes): [Skip](https://sourceware.org/binutils/docs/as/Skip.html). `.macro`: [Macro](https://sourceware.org/binutils/docs/as/Macro.html). Character constants like `'1'`: [Characters](https://sourceware.org/binutils/docs/as/Characters.html). `dec`/`inc`: [Intel SDM](https://cdrdv2.intel.com/v1/dl/getContent/671200) Vol. 2, *DEC—Decrement by 1*, *INC—Increment by 1*.

**Uninitialized data.** `.bss` reserves space that starts out all zeros: `buf: .skip 1` reserves one byte. Use it for buffers, instead of listing zeros in `.data`.

**Assembler macros.** We now repeat the same five-instruction `write` sequence often. An assembler **macro** (`.macro name, parameter, ...` … `.endm`) tells the *assembler* to paste those lines wherever the name is used; inside the macro you write a parameter as `\parameter`. It is just text substitution at assembly time; there is no call and no return, and it is not a function (those arrive in Chapter 9).

**A gotcha with `syscall`.** The kernel clobbers three registers on every `syscall`: `rax` (the return value), `rcx`, and `r11`. Never keep a loop counter or other needed value in `rcx` or `r11` across a `syscall`. The menu keeps its choice in `ebx`, which `syscall` preserves. *Source: System V psABI, Appendix A.2.1 item 2 ("The kernel destroys registers %rcx and %r11"); and the [Intel SDM](https://cdrdv2.intel.com/v1/dl/getContent/671200) Vol. 2 entry *SYSCALL—Fast System Call*, where the CPU saves the return address in `rcx` and the flags in `r11`. Note that `man 2 syscall` does *not* spell this out.*

## 6.6 OSE milestone: a menu skeleton

File: [`projects/ose-character-manager/ch06-menu/menu.asm`](../../projects/ose-character-manager/ch06-menu/menu.asm)

The main loop shows the menu, reads the first character of a line as the choice, throws away the rest of the line with an **inner loop**, then compares the choice against each option:

```gas
.L_start_main_loop:
    print menu, menu_len
    read1
    cmp   rax, 0
    jle   .L_start_quit         # end of input or error: stop
    movzx ebx, byte ptr [rip + buf] # ebx = the choice
    cmp   bl, 10                # an empty line? nothing to discard
    je    .L_start_dispatch
.L_start_discard:               # inner loop: throw away the rest of the line
    read1
    cmp   rax, 0
    jle   .L_start_dispatch
    cmp   byte ptr [rip + buf], 10 # newline ends the line
    jne   .L_start_discard
.L_start_dispatch:
    cmp   bl, '1'
    je    .L_start_show_sheet
    cmp   bl, '2'
    je    .L_start_show_mod
    cmp   bl, 'q'
    je    .L_start_quit
    print bad, bad_len
    jmp   .L_start_main_loop
```

`'1'` is a character constant: the assembler replaces it with the ASCII code of the digit one (49), a byte, not the number 1. Chapter 8 explains ASCII.

Why read one byte at a time? A keyboard delivers a whole line per `read`, but a file or pipe may deliver everything at once. Reading byte by byte, and explicitly discarding to the end of the line, behaves identically for both. This also lets you test without typing:

```console
$ printf '1\n2\nx\n\nquit now\n' | ./menu
```

That prints the sheet (1), the strength modifier (2), "Unknown choice." for `x` and for the empty line, then quits on `quit now` (only the first letter counts). Run it with `./menu < /dev/null` to see end-of-input handling: it prints `Goodbye.` and exits 0.

*Rules note:* the menu's modifier line is fixed text (STR 10 → 0 under the book's simplified rule). Chapter 10 computes it from data.

**Limits, on purpose:** one-character choices only, no number input yet. Chapter 10 adds real parsing and validation.

## 6.7 Guided exercises

1. In `sumloop.asm`, make the loop add only the first three scores. Predict the result (10 + 12 + 14) before running.
2. Rewrite `sumloop` to count **down** with `dec`/`jnz` and no `cmp`. Hint: with `ecx` starting at 6, the last score is at `[scores + rcx - 1]`.
3. In the debugger, put a breakpoint inside the menu's `.discard` loop and give it the input line `ab` (Enter), then count how many times the loop body runs for that one line. Why?

## 6.8 Independent challenges

1. Modify `sumloop` to find the **highest** score instead of the total. Write down the invariant first ("at `.next`, `eax` holds the largest of the first `ecx` scores").
2. Add option `3` to the menu that prints a message, and make capital `Q` also quit.

## 6.9 Broken program

[`debugging/broken/06-off-by-one/`](../../debugging/broken/06-off-by-one/) should exit with 71 (the total) but does not. In the debugger, find the iteration that does not belong, and the value it adds. Write the root-cause explanation and say which data it read and why that data was there.

## 6.10 Documentation exercise

Run `man 2 read` and find: (a) what the return value means, (b) what `EAGAIN` and `EINTR` are, and (c) why it is allowed to return *fewer* bytes than requested. Note that `man 2 read` describes the C library's wrapper, whose behavior matches the raw system call except that errors come back as `-1` plus a code instead of a negative `rax`. (You will use manual pages seriously in Chapter 23.)

## 6.11 Summary

- A loop is a backward jump under a condition: initialize, body, update, test.
- An invariant describes what is true at the top of every iteration; check loops by their first and last iteration.
- `dec`/`jnz` is the idiom for counting down.
- Every interactive program has a main loop: show, read, handle, repeat.
- `read` returns the byte count; zero means end of input and must be handled.
- `syscall` clobbers `rax`, `rcx`, and `r11`.

## 6.12 Transfer

*Checked:* the code and results below come from `ch06` files in [`reference/language-checks/`](../../../reference/language-checks/) (rerun with `make`); tested with GCC 15.2, rustc 1.99.1, Zig 0.17.0, Python 3.14.4.

`for`, `while`, and `do … while` all compile to this: a label, a body, a compare, and a conditional jump back. This is the C function `sum` (a `for` loop over an array) at `-O0`; the loop is the lines from `.L3` to `jl .L3`:

<!-- listing: ../../projects/ose-character-manager/ch06-menu/menu.asm:54-80 -->
```gas
.L_start_main_loop:
    print menu, menu_len

    read1
    cmp   rax, 0
    jle   .L_start_quit         # end of input or error: stop
    movzx ebx, byte ptr [rip + buf] # ebx = the first character: the choice
# (syscall preserves rbx; it clobbers rax, rcx, r11)

    cmp   bl, 10                # an empty line? nothing to discard
    je    .L_start_dispatch
.L_start_discard:               # inner loop: throw away the rest of the line
    read1
    cmp   rax, 0
    jle   .L_start_dispatch     # input ended mid-line: act on what we have
    cmp   byte ptr [rip + buf], 10 # newline ends the line
    jne   .L_start_discard

.L_start_dispatch:
    cmp   bl, '1'
    je    .L_start_show_sheet
    cmp   bl, '2'
    je    .L_start_show_mod
    cmp   bl, 'q'
    je    .L_start_quit
    print bad, bad_len
    jmp   .L_start_main_loop
```

An infinite loop is a jump to itself: C's `while (1) { }` compiled at `-O2` to `.L2: jmp .L2`, and Rust's `loop {}` to `.LBB1_1: jmp .LBB1_1`.

**Python** does not run on the CPU's jump instructions directly. Its compiled *bytecode* for `for x in lst:` has the same shape (`GET_ITER`, `FOR_ITER`, and a `JUMP_BACKWARD`), but it is the interpreter, itself a machine-code program, that carries it out.

**OSE milestone:** menu skeleton with a main loop (first part of Checkpoint B).
