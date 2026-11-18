# Chapter 9 — Functions and the Stack

**Prerequisites:** Chapters 4–8. You have already seen `syscall` (a request to the kernel) and *macros* (pasted text). Now you write real functions.

**By the end of this chapter you can:**
- Explain what the stack is and what `push`, `pop`, `call`, and `ret` do to it.
- Follow the System V AMD64 calling convention: where arguments go, where results come back, which registers a function must preserve.
- Write a function with a stack frame and local variables.
- Write a recursive function and read its frames in the debugger.
- Refactor the OSE character sheet into functions.

## 9.1 Why functions?

In Chapter 8 the same few lines to print a number were pasted wherever they were needed, by a macro. A **function** is a single copy of the code that any part of the program can *call*; when it finishes, execution returns to the instruction after the call. One copy means one place to fix a bug, and a smaller program.

The mechanism is two instructions and a region of memory called the stack.

## 9.2 The stack

> **Cheat sheet.** Appendix C §C.5 (`push`, `pop`, `call`, `ret`, and a picture of a stack frame).

The **stack** is a region of memory used as a last-in, first-out pile. The register `rsp` (the **stack pointer**) holds the address of its top. Two facts to memorize:

- The stack **grows downward**: pushing moves `rsp` to a *lower* address.
- Every stack item here is 8 bytes.

| Instruction | Effect |
|---|---|
| `push x` | `rsp = rsp - 8`, then store `x` at `[rsp]` |
| `pop x` | load `x` from `[rsp]`, then `rsp = rsp + 8` |
| `call f` | push the **return address** (the address of the next instruction), then jump to `f` |
| `ret` | pop an address from the stack into `rip` |

> **Look it up.** [Intel SDM](https://cdrdv2.intel.com/v1/dl/getContent/671200) Vol. 2: *PUSH—Push Word, Doubleword, or Quadword Onto the Stack*, *POP—Pop a Value From the Stack*, *CALL—Call Procedure*, *RET—Return From Procedure*. Vol. 1: §6.2 *Stacks* (especially §6.2.5 *Stack Behavior in 64-Bit Mode*) and §6.4.1 *Near CALL and RET Operation*. GDB: [Backtraces](https://sourceware.org/gdb/current/onlinedocs/gdb.html/Backtrace.html).

### Watch it happen

File: [`stack.asm`](stack.asm). It pushes two values, pops them in the reverse order, and calls an empty function. Here is `rsp` at each instruction (your addresses will differ; only the *changes* matter, because stack addresses depend on your environment):

```text
instruction            rsp afterwards
push rax               0x7fffffffdb78     (down 8)
push rbx               0x7fffffffdb70     (down 8)
pop rcx                0x7fffffffdb78     (up 8;   rcx = 222, the last value pushed)
pop rdx                0x7fffffffdb80     (up 8;   rdx = 111)
call show_return       0x7fffffffdb78     (down 8: the return address was pushed)
ret                    0x7fffffffdb80     (up 8:   back where it started)
```

At the entry of `show_return`, the top of the stack holds the return address:

```console
(lldb) breakpoint set -f stack.asm -l 22      # the ret inside show_return
(lldb) run
(lldb) x/gx $rsp
0x7fffffffdb78: 0x0000000000401017
```

and `0x401017` is the address of the label `after_call`, the instruction right after the `call`. `ret` takes that value off the stack and puts it in `rip`, and the program resumes there. **That is all a function return is.**

Also notice what was at the very top when the program started: the number `1` (`x/2gd $rsp` before any `push` shows it: in LLDB, `0x7fffffffdb78: 4198423` is the return address in decimal and `0x7fffffffdb80: 1` is `argc`). That is `argc`, the count of command-line arguments, which the kernel places on the stack for `_start`.

## 9.3 The calling convention

> **Cheat sheet.** Appendix C §C.6: the function-call and system-call conventions side by side.

Two functions written by different people (or by a compiler) can work together only if they agree on **where arguments go, where the result comes back, and who may change which registers**. This agreement is an **ABI** (application binary interface). On Linux x86-64 it is the **System V AMD64 ABI**:

| | Rule |
|---|---|
| Integer/pointer arguments | `rdi`, `rsi`, `rdx`, `rcx`, `r8`, `r9`, in that order. More go on the stack. |
| Return value | `rax` (a second one in `rdx`) |
| **Caller-saved** (a function may change them freely) | `rax`, `rcx`, `rdx`, `rsi`, `rdi`, `r8`–`r11` |
| **Callee-saved** (a function must give them back unchanged) | `rbx`, `rbp`, `r12`–`r15`, and `rsp` |

> **Look it up.** The [System V AMD64 psABI](https://gitlab.com/x86-psabi/x86-64-abi): §3.2.3 *Parameter Passing* has Figure 3.4, *Register Usage* (the "preserved across function calls" column is the callee-saved column), and §3.2.2 *The Stack Frame*. (These section numbers are from the version 1.0 draft; check the current edition.)

Two terms to keep apart:

- **Caller:** the code that executes `call`. If it has a value in a caller-saved register that it still needs after the call, *it* must save it (to a callee-saved register, or onto the stack).
- **Callee:** the function being called. If it wants to use a callee-saved register, *it* must save the old value first and restore it before `ret`.

This is why Chapter 6's loop counter lived in `r12`/`rbx` instead of `rcx`: `syscall` does not honor *this* convention, it destroys `rcx` and `r11`. A syscall is a request to the kernel with its own rules (the argument registers even differ: the 4th argument is `r10`, not `rcx`). A *function call* follows the System V convention. Chapter 25 puts the two side by side.

### Stack alignment

The ABI also requires that **`rsp + 8` is a multiple of 16 at the first instruction of a function** (equivalently: `rsp` is a multiple of 16 just before the `call`, and `call` pushes 8 bytes). This matters little in our own functions but a lot when you call library code (Chapter 25), where a misaligned stack can crash the program. We follow the rule from the start. In `functions.asm` and `sheet.asm` the comments show where `push` and `sub rsp, 8` keep `rsp` aligned. I checked that in GDB: at the entry of `strlen`, `write_num`, `write_z`, and `write_buf`, `(rsp + 8) % 16` is 0.

## 9.4 Writing functions

File: [`functions.asm`](functions.asm). Three functions, each with its contract written above it:

<!-- listing: functions.asm:15-26 -->
```gas
# sum_bytes(rdi = address, rsi = count)  ->  eax = total
# A "leaf" function: it calls nothing, and uses only caller-saved registers.
sum_bytes:
    xor   eax, eax
    xor   ecx, ecx
.Lsum_bytes_next:
    movzx edx, byte ptr [rdi + rcx]
    add   eax, edx
    inc   ecx
    cmp   rcx, rsi
    jb    .Lsum_bytes_next
    ret
```

`sum_bytes` is a **leaf function**: it calls nothing, and uses only caller-saved registers, so it needs no saving and no frame. `modifier(edi) -> eax` is the Chapter 5 rule as a function returning −1, 0, or +1.

`total_modifiers` calls `modifier` six times, so it must keep its pointer and running total somewhere that survives calls: in `rbx` and `r12`, which are callee-saved. That obliges it to save the caller's values first, and restore them in reverse order:

```gas
total_modifiers:
    push  rbx                       # save the caller's rbx
    push  r12
    sub   rsp, 8                    # keep rsp 16-aligned
    ...                              # use rbx and r12 freely
    add   rsp, 8
    pop   r12                       # restore, in reverse order
    pop   rbx
    ret
```

To see that the contract holds, `_start` plants marker values (`ebx = 0xBBBB`, `r12d = 0xCCCC`) before calling it. In the debugger afterwards (a breakpoint on the line `mov edi, eax`, `breakpoint set -f functions.asm -l 78`):

```console
(lldb) p/x $rbx
(unsigned long) 0x000000000000bbbb
(lldb) p/x $r12
(unsigned long) 0x000000000000cccc
(lldb) p/d $r13        # set before the call; sum_bytes' result, kept safe
(unsigned long) 71
```

Both markers came back unchanged. <!-- expect: ./functions; echo $? => 2 -->The program exits with 2: the six modifiers (0, 0, +1, 0, +1, 0) sum to 2.

## 9.5 Stack frames and local variables

A function can reserve space for **local variables** by lowering `rsp`. The conventional **prologue** and **epilogue** also set up a **frame pointer**, `rbp`, so that locals and arguments have fixed addresses relative to it:

```gas
f:
    push  rbp               # save the caller's frame pointer
    mov   rbp, rsp          # our frame pointer
    sub   rsp, 16           # room for 16 bytes of locals: [rsp] .. [rsp+15]
    ...
    leave                   # mov rsp, rbp ; pop rbp
    ret
```

`leave` undoes the prologue in one instruction. Section 3.2.2 of the ABI gives the layout: at `rbp` is the saved caller's `rbp`, just above it (`8(%rbp)`) is the return address, and the locals sit below. Compilers often omit the frame pointer to free `rbp` as a normal register (the ABI says it is optional); Chapter 25 shows both forms.

`write_num` in the sheet uses this pattern: its digit buffer is a 16-byte local variable on the stack, not a fixed `.bss` buffer. That is better: every call gets its own buffer, and the memory is released automatically when the function returns.

> **Look it up.** *LEAVE—High Level Procedure Exit* in [Intel SDM](https://cdrdv2.intel.com/v1/dl/getContent/671200) Vol. 2.

## 9.6 Recursion

A function may call itself. Each call gets a new frame, so each has its own copy of its locals and saved registers. File: [`recursion.asm`](recursion.asm), `factorial(n) = n × factorial(n−1)`:

<!-- run: ./recursion; echo $? -->
```console
$ make && ./recursion; echo $?
120
```

Stop at the deepest call and ask the debugger for the **backtrace** of active calls. A conditional breakpoint (`-c`) stops only when the condition is true, here when `edi` (n) is 0:

```console
(lldb) breakpoint set -n factorial -c '$edi == 0'
(lldb) run
(lldb) bt
* thread #1, name = 'recursion', stop reason = breakpoint 1.1
  * frame #0: 0x0000000000401001 recursion`factorial at recursion.asm:13
    frame #1: 0x000000000040101b recursion`factorial at recursion.asm:23
    frame #2: 0x000000000040101b recursion`factorial at recursion.asm:23
    frame #3: 0x000000000040101b recursion`factorial at recursion.asm:23
    frame #4: 0x000000000040101b recursion`factorial at recursion.asm:23
    frame #5: 0x000000000040101b recursion`factorial at recursion.asm:23
    frame #6: 0x000000000040102f recursion`_start at recursion.asm:33
```

(LLDB stops one instruction into `factorial`, after `push rbp`; it skips what it takes for a function prologue. GDB's equivalent is `break factorial if $edi == 0`.)

Six `factorial` frames (for n = 5, 4, 3, 2, 1, 0) and `_start` below them. Every `factorial` frame has the same return address, `0x40101b`, the instruction after the recursive `call`; only `_start` returns to `0x40102f`. Dump the raw stack at that moment (`x/14gx $rsp`; LLDB shows two 8-byte values per line) and the pattern repeats once per frame: return address, padding, the saved `rbx` (that frame's `n`), the saved `rbp`. Recursion works because each frame stores *its own* `n`; if all calls shared one register, they would overwrite each other. (`bt` works here because the functions use the standard `push rbp` / `mov rbp, rsp` prologue.)

Recursion costs stack space for every active call. Chapter 15 returns to this when comparing data structures; an infinitely recursive function eventually runs the stack out of memory and crashes (a "stack overflow").

## 9.7 OSE milestone: the sheet, refactored

File: [`projects/ose-character-manager/ch09-sheet/sheet.asm`](../../projects/ose-character-manager/ch09-sheet/sheet.asm)

The three macros from Chapter 8 become real functions with documented contracts:

| Function | Arguments | Does |
|---|---|---|
| `write_buf` | `rdi` address, `rsi` length | writes to standard output; returns bytes written or `-errno` in `rax` |
| `strlen` | `rdi` zero-terminated string | returns its length in `rax` |
| `write_z` | `rdi` zero-terminated string | `strlen`, then `write_buf` |
| `write_p` | `rdi` length-prefixed string | reads the length byte, then `write_buf` |
| `write_num` | `edi` unsigned number | converts to decimal in a local buffer, then `write_buf` |

`write_z` and `write_p` end with `jmp write_buf` instead of `call` then `ret`. This **tail call** reuses the current return address: `write_buf`'s `ret` returns straight to our caller. Note `write_z` has to `push rdi` before `call strlen` and `pop` it after, because `rdi` is caller-saved and `strlen` is allowed to change it.

The main program keeps its loop index in `r12` and the score in `r14`, both callee-saved, so the functions it calls cannot disturb them. The output is the same as before: I checked that it is **byte-for-byte identical** to the hand-typed sheet from Checkpoint A (`diff` reports no difference), and the same score tests (0, 99 accepted; 100 rejected with status 1) behave as in Chapter 8. A refactor should change the structure, not the behavior, and a `diff` against the old output is the cheapest test of that.

## 9.8 Guided exercises

1. Trace `stack.asm` yourself in the debugger. Write down `rsp` after each instruction and check against the table in §9.2. Why does `ret` change `rsp` by +8?
2. Write `max2(edi, esi) -> eax`, the larger of two unsigned numbers. Call it with (7, 12) and (200, 3).
3. Turn Chapter 6's "highest score" loop into a function `highest(rdi = array, rsi = count) -> eax` and call it on the six scores.
4. Write a recursive `power(edi = base, esi = exp) -> eax`. Test with 3⁵ = 243. (Which register will hold the base across the recursive call, and what must the function therefore do?)

## 9.9 Independent challenges

1. **Seven arguments.** Write `sum7(a, b, c, d, e, f, g)` that adds seven numbers. The first six arrive in registers; the seventh is on the stack. Work out where it is at function entry (hint: `call` pushed the return address on top of it) and what the *caller* must do to keep `rsp` aligned.
2. **Recursive Fibonacci:** `fib(0) = 0`, `fib(1) = 1`, `fib(n) = fib(n−1) + fib(n−2)`. Compute `fib(10) = 55`. Use `bt` to see the call tree's depth.

## 9.10 Broken programs

Both are in `debugging/broken/`. Diagnose with the debugger, and explain the root cause in writing.

- [`09-clobbered-register/`](../../debugging/broken/09-clobbered-register/) should print `tick` three times but prints it once. Nothing crashes. (Hint: where does `main` keep its counter?)
- [`09-unbalanced-stack/`](../../debugging/broken/09-unbalanced-stack/) prints `hi` and then crashes. Find the *address* the CPU tried to execute, and work out why it is that number.

## 9.11 Documentation exercise

In the psABI, find Figure 3.4 *Register Usage* and list every register marked "Yes" under *Preserved across function calls*. Then find, in §3.2.2, the sentence about the alignment of `%rsp + 8`, and the paragraph about the **red zone** (a 128-byte area below `rsp` that a leaf function may use without adjusting `rsp`). Why is the red zone safe only for leaf functions?

## 9.12 Summary

- The stack is a last-in, first-out region addressed by `rsp`; it grows down. `call` pushes the return address; `ret` pops it into `rip`.
- The System V convention: arguments in `rdi, rsi, rdx, rcx, r8, r9`; result in `rax`; callee-saved `rbx, rbp, r12–r15`; stack aligned to 16 at calls.
- A function that uses callee-saved registers saves them and restores them in reverse order; a caller that needs a caller-saved value after a call saves it itself.
- Locals live in the function's frame: lower `rsp` and (conventionally) use `rbp`; `leave` and `ret` undo it.
- Each recursive call has its own frame. `bt` shows them.
- Unbalanced `push`/`pop` makes `ret` jump to garbage; clobbering a callee-saved register breaks the caller silently.

## 9.13 Transfer

*Checked:* the code and results below come from `ch09` files in [`reference/language-checks/`](../../../reference/language-checks/) (rerun with `make`); tested with GCC 15.2, rustc 1.99.1, Zig 0.17.0, Python 3.14.4.

A "stack trace" is a walk down the call chain. **Rust** builds it from the machine stack, like GDB's `bt`: with `RUST_BACKTRACE=1`, a panic three calls deep prints the frames `c`, `b`, `a`, and `main`. **Python** builds its traceback from its *own* frame objects, not from machine frames: `sys._getframe()` returns an object of type `frame`, and following its `f_back` chain printed `c <- b <- a <- <module>`.

**Tail calls.** In §9.7, `write_z` ends with `jmp write_buf` instead of `call` then `ret`. GCC does the same: for `int g(int x) { return f(x + 1); }` the `-O2` output ends in `jmp f@PLT`, and at `-O0` it is an ordinary `call f@PLT`.

**Stack overflow** is literally the stack running out of space. For a function that calls itself forever:

| Language | Result |
|---|---|
| **C** | `Segmentation fault` (exit status 139 = 128 + signal 11) |
| **Rust** | `thread 'main' has overflowed its stack` (exit status 134 = signal 6, abort) |
| **Python** | `RecursionError: maximum recursion depth exceeded`: Python counts the depth itself and stops with an exception |

C compilers follow the System V calling convention of this chapter, and Rust and Zig do too for functions declared for it (`extern "C"` in Rust, `export` in Zig). That is why assembly can call them and they can call assembly: Chapter 24 links an assembly `main` to a C, a Rust, and a Zig function and runs the result.

**OSE milestone:** the character sheet is built from reusable functions (`write_buf`, `write_z`, `write_p`, `write_num`, `strlen`) with the output unchanged.
