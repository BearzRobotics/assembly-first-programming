# Chapter 7 — Recognizing Compiler Output

<!-- diagrams: 5 -->

**Prerequisites:** [Book 1, Chapter 9](../../../book_001/chapters/09-functions/README.md) (calls, the stack, the System V convention), [Book 1, Chapter 25](../../../book_001/chapters/25-c-ffi/README.md) (compiler output with `-O0` and `-O2`), and Book 2, Chapters 4 and 6 (reading disassembly, working in Ghidra).

**By the end of this chapter you can:**
- Say, from a few instructions, which optimization level and which compiler probably produced them.
- Recognize the patterns a compiler leaves behind: the `-O0` frame, constant folding, strength reduction, inlining, tail calls, vectorization, switch lowering, table dispatch, builtins, the stack protector, position-independent addressing.
- Recognize the functions that a compiler and linker add to a program, and the Microsoft x64 variants of a few patterns.
- Explain why Ghidra's decompiler output at `-O2` does not look like the source, and what to do about it.
- Recover a small function from its machine code and prove that your C does the same thing.

You will not read a program the way its author wrote it. You read what a **compiler** decided. A compiler is allowed to replace your code with anything that does the same observable thing, and at `-O2` it does so aggressively. This chapter is a field guide to those decisions. Every listing in it was produced by a script from a real build, and the text is checked against the machine code.

## 7.1 One source, thirty object files

The chapter has one source file of small functions, [`samples/patterns.c`](samples/patterns.c), and two more for the exercises. The Makefile compiles each (compiles, not links) with **gcc 15.2.0** and **clang 21.1.8** at five optimization levels: `-O0` (none), `-O1`, `-O2`, `-O3` and `-Os` (small code). That is 30 object files in `out/` (10 for each source), and four more builds of `patterns.c` that change one thing: 14 directories in all.

<!-- expect: gcc --version | head -1 => 15.2.0 -->
<!-- expect: clang --version | head -1 => 21.1.8 -->
<!-- expect: ls out | wc -l => 14 -->

```text
   patterns.c ──► gcc   -O0 -O1 -O2 -O3 -Os ──►  out/gcc-O0/patterns.o   ... out/gcc-Os/patterns.o
   (source:      ──► clang -O0 -O1 -O2 -O3 -Os ──►  out/clang-O0/patterns.o ... out/clang-Os/patterns.o
   the answer key)        + 3 one-flag builds (PIE, stack protector, frame pointer) + clang for Windows
```

To look at one function, use [`show.py`](show.py). It runs `objdump -d -r -M intel` and removes everything that is not an instruction: addresses, instruction bytes, alignment padding (`nop`s the assembler adds so that loops start on a good boundary: they are not a decision about your program), and objdump's own comments. A jump inside the function becomes a label `.L0`, `.L1` (numbered in address order), and a call to another function is written with its name. `show.py --table FUNCTION` counts instructions for every build.

Three things to keep in mind from the start.
1. **A compiler's output is a function of the source, the compiler's version and the flags.** Change one and the machine code can change. Everything in this chapter is "what these two compilers did", and the numbers belong to those versions.
2. **Recognition is by pattern, not by rule.** The same idea comes out differently in gcc and clang (you will see it below), and both are correct.
3. **The binary you investigate has no source.** Here we keep the source as an answer key so that every claim can be checked. In your own work you cannot check, so the habit to learn is to *predict* from the pattern and then *test* the prediction (Chapter 9).

## 7.2 The same function at five levels

`sum_to(n)` adds the numbers from 0 to n-1 with a loop. The number of instructions in each build:

<!-- run: python3 show.py --table sum_to -->
```text
           O0   O1   O2   O3   Os
gcc        15   12   18   49    9
clang      18   11   11   11   11
```

Two surprises. gcc's `-O2` build is *larger* than its `-O1` build, and its `-O3` build is more than four times as large as its `-O1` build (53 instructions against 13). clang's `-O1`, `-O2` and `-O3` builds are all the same size (12 instructions). Look at what is inside.

At `-O0` the compiler does not optimize: it translates each C statement on its own.

<!-- run: python3 show.py sum_to gcc-O0 -->
```text
    push rbp
    mov rbp,rsp
    mov DWORD PTR [rbp-0x14],edi
    mov DWORD PTR [rbp-0x4],0x0
    mov DWORD PTR [rbp-0x8],0x0
    jmp .L1
.L0:
    mov eax,DWORD PTR [rbp-0x8]
    add DWORD PTR [rbp-0x4],eax
    add DWORD PTR [rbp-0x8],0x1
.L1:
    mov eax,DWORD PTR [rbp-0x8]
    cmp eax,DWORD PTR [rbp-0x14]
    jl .L0
    mov eax,DWORD PTR [rbp-0x4]
    pop rbp
    ret
```

At `-O2`, gcc has unrolled the loop by two (`lea edx,[rdx+rax*2+0x1]` adds *two* terms per pass and `add eax,0x2` steps by two), with extra code before the loop to handle an odd count:

<!-- run: python3 show.py sum_to gcc-O2 -->
```text
    test edi,edi
    jle .L2
    xor eax,eax
    xor edx,edx
    test dil,0x1
    je .L0
    mov eax,0x1
    cmp edi,0x1
    je .L1
.L0:
    lea edx,[rdx+rax*2+0x1]
    add eax,0x2
    cmp edi,eax
    jne .L0
.L1:
    mov eax,edx
    ret
.L2:
    xor edx,edx
    mov eax,edx
    ret
```

And clang at `-O2` has removed the loop altogether. It noticed that the sum has a **closed form**:

<!-- run: python3 show.py sum_to clang-O2 -->
```text
    test edi,edi
    jle .L0
    lea eax,[rdi-0x1]
    lea ecx,[rdi-0x2]
    imul rcx,rax
    shr rcx,1
    lea eax,[rdi+rcx*1]
    dec eax
    ret
.L0:
    xor eax,eax
    ret
```

The multiplication `(n-1)(n-2)` divided by 2 (`shr rcx,1`) plus `n-1` is the same number as the loop's sum. [Exercise 2](#615-guided-exercises) checks it for you. The consequence for a reverse engineer: **a loop in the source does not mean a loop in the binary, and a missing loop does not mean the source had none.** At `-O3` gcc went the other way and vectorized (§7.7).

## 7.3 `-O0`: every variable lives in memory

The first thing to recognize is the unoptimized build, because it is the easiest to read and the most common in samples written by people who did not think about it. Reading the `-O0` listing above:

```text
   high addresses
   +------------------------+
   | return address         |   <- call pushed it
   +------------------------+
   | saved rbp              |   <- push rbp
   +------------------------+ <- rbp points here after mov rbp,rsp
   | s            [rbp-0x4] |   each C variable has a home on the stack
   | i            [rbp-0x8] |   (the compiler does not reuse a register for it)
   | n (spilled)  [rbp-0x14]|   <- the argument arrived in edi and was stored at once
   +------------------------+
   low addresses
```

The signs of `-O0`: a frame set up with `push rbp` / `mov rbp,rsp` (the **frame pointer**), the argument stored to `[rbp-0x14]` in the first instruction after it, every use of a variable a load from `[rbp-X]`, every assignment a store, and the loop as a jump to the test at the bottom (`jmp .L1` over the body). The decompiler's view is the clearest here: Ghidra names the stack slots `local_10`, `local_c` and the parameter `param_1` ([Chapter 6](../06-working-in-ghidra/README.md)). Where there is `local_` plus a hexadecimal number, the number is the slot's offset from the frame.

## 7.4 What `-O1` and `-O2` take away

**Registers replace the stack.** In the `-O2` listing above there is no `rbp`, no `sub rsp`, and no memory access at all: `s` and `i` live in `eax` and `edx`. **The frame pointer is gone:** with `-fomit-frame-pointer` (the default at `-O1` and above) `rbp` becomes an ordinary register, and the function reaches its stack through `rsp`. You can see the difference in a function that needs a stack frame, `readline` (a 16-byte buffer on the stack). First as built normally, then with `-fno-omit-frame-pointer`:

<!-- run: python3 show.py readline gcc-O2 gcc-O2-fp -->
```text
--- gcc-O2
    sub rsp,0x18
    mov rdx,QWORD PTR [rip+stdin]
    mov esi,0x10
    mov rdi,rsp
    call fgets
    test rax,rax
    je .L0
    mov rdi,rsp
    call puts
.L0:
    add rsp,0x18
    ret
--- gcc-O2-fp
    push rbp
    mov esi,0x10
    mov rbp,rsp
    sub rsp,0x10
    mov rdx,QWORD PTR [rip+stdin]
    lea rdi,[rbp-0x10]
    call fgets
    test rax,rax
    je .L0
    lea rdi,[rbp-0x10]
    call puts
.L0:
    leave
    ret
```

Without the frame pointer, `rsp` points at the buffer (`mov rdi,rsp`). With it, the buffer is addressed from `rbp` (`lea rdi,[rbp-0x10]`) and the function ends with `leave`. **This matters to you:** many tools (profilers, debuggers' backtraces) walk the chain of saved `rbp` values, and in an optimized binary that chain does not exist; debuggers and Ghidra have to find the frames from other information (the unwind tables in `.eh_frame`).

**Constants are folded and dead code is deleted.** `fixed` returns `6 * 7` and `dead` computes a value it never uses:

<!-- run: python3 show.py fixed gcc-O0 gcc-O2 -->
```text
--- gcc-O0
    push rbp
    mov rbp,rsp
    mov DWORD PTR [rbp-0x4],0x6
    mov DWORD PTR [rbp-0x8],0x7
    mov eax,DWORD PTR [rbp-0x4]
    imul eax,DWORD PTR [rbp-0x8]
    pop rbp
    ret
--- gcc-O2
    mov eax,0x2a
    ret
```

<!-- run: python3 show.py dead gcc-O0 gcc-O2 -->
```text
--- gcc-O0
    push rbp
    mov rbp,rsp
    mov DWORD PTR [rbp-0x14],edi
    mov edx,DWORD PTR [rbp-0x14]
    mov eax,edx
    shl eax,0x3
    add eax,edx
    shl eax,0x2
    add eax,edx
    mov DWORD PTR [rbp-0x4],eax
    mov eax,DWORD PTR [rbp-0x14]
    add eax,0x1
    pop rbp
    ret
--- gcc-O2
    lea eax,[rdi+0x1]
    ret
```

At `-O0` the multiplication is done at run time and `dead` computes `x*37` (as `shl`, `add`, `shl`, `add`) and stores it in a slot nobody reads. At `-O2`, `fixed` is `mov eax,0x2a` (42) and `dead` is only the `x + 1`, written as a `lea`. **A computation present in the source can be absent from the binary.** If you are looking for where something is calculated and cannot find it, it may never have been.

## 7.5 Strength reduction: multiplying and dividing by constants

A multiplication by a small constant is rarely a `mul`. A division by a constant is never a `div`. Here are the `-O2` builds:

<!-- run: python3 show.py times10 gcc-O2 clang-O2 -->
```text
--- gcc-O2
    lea eax,[rdi+rdi*4]
    add eax,eax
    ret
--- clang-O2
    add edi,edi
    lea eax,[rdi+rdi*4]
    ret
```

<!-- run: python3 show.py times7 gcc-O2 -->
```text
    lea eax,[rdi*8+0x0]
    sub eax,edi
    ret
```

`lea eax,[rdi+rdi*4]` is `x + 4x`, which is `5x`; doubling it gives `10x`. The two compilers chose a different order (`lea` then `add`, or `add` then `lea`). `lea eax,[rdi*8+0x0]` followed by `sub eax,edi` is `8x - x = 7x`. The `lea` is being used for arithmetic, not for addresses (Book 1, Chapter 4).

Division by a constant is replaced by a multiplication by a "magic number" and a shift, because multiplying is much faster than dividing:

<!-- run: python3 show.py div10 gcc-O2 -->
```text
    mov eax,edi
    mov edx,0xcccccccd
    imul rax,rdx
    shr rax,0x23
    ret
```

<!-- run: python3 show.py div100 gcc-O2 -->
```text
    movsxd rax,edi
    sar edi,0x1f
    imul rax,rax,0x51eb851f
    sar rax,0x25
    sub eax,edi
    ret
```

<!-- run: python3 show.py mod8 gcc-O2 -->
```text
    mov edx,edi
    sar edx,0x1f
    shr edx,0x1d
    lea eax,[rdi+rdx*1]
    and eax,0x7
    sub eax,edx
    ret
```

```text
   x / 10 (unsigned, 32 bits)          the magic number is  ceil(2^35 / 10) = 0xCCCCCCCD
   +--------+     +----------------+     +-----------------+
   |   x    | * 0xCCCCCCCD (64-bit) | >> 35 |  x / 10   |
   +--------+     +----------------+     +-----------------+
                      x * 0xCCCCCCCD = x * 2^35 / 10 + a small error, and the error never reaches the next integer
```

How do we know the sequences are right? [`samples/magic.c`](samples/magic.c) writes each sequence out step by step and compares it with C's `/` and `%` for **every** one of the 2^32 values:

<!-- run: ./magic -->
```text
x / 10  (unsigned): 0 of 4294967296 values differ
x / 100 (signed):   0 of 4294967296 values differ
x % 8   (signed):   0 of 4294967296 values differ
```

**What to recognize.** A multiplication by a large, odd-looking constant followed by a right shift means a **division by a constant**. The shift amount tells you the divisor's scale (`>> 0x23` and `0xCCCCCCCD` are 10; `>> 0x25` and `0x51EB851F` are 100). For a signed division there is an extra step that corrects negative numbers (`sar edi,0x1f` followed by `sub eax,edi`). The decompiler does this recognition for you, and prints `/ 100` (the `apply_fee` function of Chapter 6 divided by 100 this way). When it does not, look for the pattern yourself.

`x % 8` for a *signed* x is not a simple `and eax,7`: for a negative number the answer must be negative or zero, so the sequence first adds a bias made from the sign bit and subtracts it again.

## 7.6 Inlining and tail calls

`sumsq(a)` is `sq(a) + sq(a+1)`, where `sq` is a small `static` function. At `-O0` it is two calls. At `-O2` it is no call at all, and `sq` is not in the object file:

<!-- run: python3 show.py sumsq gcc-O0 gcc-O2 -->
```text
--- gcc-O0
    push rbp
    mov rbp,rsp
    push rbx
    sub rsp,0x8
    mov DWORD PTR [rbp-0xc],edi
    mov eax,DWORD PTR [rbp-0xc]
    mov edi,eax
    call sq
    mov ebx,eax
    mov eax,DWORD PTR [rbp-0xc]
    add eax,0x1
    mov edi,eax
    call sq
    add eax,ebx
    mov rbx,QWORD PTR [rbp-0x8]
    leave
    ret
--- gcc-O2
    lea eax,[rdi+0x1]
    imul eax,eax
    imul edi,edi
    add eax,edi
    ret
```

<!-- expect: nm out/gcc-O0/patterns.o | grep -c ' t sq' => 1 -->
<!-- expect: nm out/gcc-O2/patterns.o | grep -c ' t sq' => 0 -->

**Inlining** copies the body of the callee into the caller. A function that *was* in the source may have no function in the binary: `nm` shows `sq` at `-O0` and nothing at `-O2`. The consequence is the one you saw with `dead`: do not expect the call graph of the source.

`tail(x)` returns `helper(x + 1)`. At `-O2` it is not a `call` followed by `ret`; it is a jump:

<!-- run: python3 show.py tail gcc-O0 gcc-O2 -->
```text
--- gcc-O0
    push rbp
    mov rbp,rsp
    sub rsp,0x10
    mov DWORD PTR [rbp-0x4],edi
    mov eax,DWORD PTR [rbp-0x4]
    add eax,0x1
    mov edi,eax
    call helper
    leave
    ret
--- gcc-O2
    add edi,0x1
    jmp helper
```

A **tail call** reuses the caller's frame: the callee returns directly to the caller's caller. In a debugger there is no frame for `tail` in a backtrace. In Ghidra, a function that ends in `jmp` to another function is a thunk or a tail call, and the decompiler shows `return helper(x + 1);`. A stray `jmp` to a function in the middle of a function is also how some compilers share code (a "shared return").

## 7.7 Loops: unrolling and vectorization

`dot` computes a dot product. How many instructions in each build?

<!-- run: python3 show.py --table dot -->
```text
           O0   O1   O2   O3   Os
gcc        29   16   18   58   13
clang      25   14   57   57   14
```

At `-O3` (and, for clang, already at `-O2`) the count jumps to 57 or 58. The loop has been **vectorized**: it processes four `int`s per pass with SSE instructions. The part of the `gcc -O3` build that does the work:

<!-- run: python3 show.py dot gcc-O3 | head -24 -->
```text
    mov ecx,edx
    test edx,edx
    jle .L2
    lea eax,[rdx-0x1]
    cmp eax,0x2
    jbe .L5
    shr edx,0x2
    xor eax,eax
    pxor xmm3,xmm3
    shl rdx,0x4
.L0:
    movdqu xmm0,XMMWORD PTR [rdi+rax*1]
    movdqu xmm2,XMMWORD PTR [rsi+rax*1]
    add rax,0x10
    movdqa xmm1,xmm0
    psrlq xmm0,0x20
    pmuludq xmm1,xmm2
    psrlq xmm2,0x20
    pmuludq xmm0,xmm2
    pshufd xmm1,xmm1,0x8
    pshufd xmm0,xmm0,0x8
    punpckldq xmm1,xmm0
    paddd xmm3,xmm1
    cmp rax,rdx
```

`movdqu` loads 16 bytes (four `int`s) from each array; `pmuludq` multiplies, two lanes at a time (the shifts and `pshufd` rearrange the lanes: SSE2 has no instruction that multiplies four 32-bit lanes and keeps the low halves); `paddd` adds four numbers at once. After the loop come instructions that add the four partial sums together, and a second, scalar loop for the last one to three elements. **A vectorized loop has three parts: a check on the count, the vector loop, and a scalar tail.** Book 1, Chapter 16 built such a loop by hand.

<!-- expect: python3 show.py dot gcc-O3 | grep -c 'paddd' => 3 -->
<!-- expect: python3 show.py dot gcc-O2 | grep -c 'xmm' => 0 -->

## 7.8 `switch`: a chain, a table, or an indirect jump

There are three ways to compile a `switch`, and the compiler chooses by the case values. `classify` maps 0..5 to six constants. `dispatch` does different arithmetic in each of six cases. `sparse` has three cases far apart (3, 100, 5000).

<!-- run: python3 show.py classify gcc-O2 -->
```text
    cmp edi,0x5
    ja .L0
    mov edi,edi
    mov eax,DWORD PTR [rdi*4+.rodata]
    ret
.L0:
    mov eax,0xffffffff
    ret
```

`classify` is not a jump at all: the six answers are stored as an **array of constants** in `.rodata`, and the code indexes it (`mov eax,DWORD PTR [rdi*4+.rodata]`) after one comparison for the default. `dispatch` has cases that cannot be a table of constants, so gcc builds a **jump table**:

<!-- run: python3 show.py dispatch gcc-O2 | head -5 -->
```text
    cmp edi,0x5
    ja .text.unlikely
    mov edi,edi
    jmp QWORD PTR [rdi*8+.rodata]
    lea eax,[rsi*4+0x0]
```

`cmp edi,0x5` / `ja` is the bounds check for the default case (the target is a section gcc named `.text.unlikely`: it keeps the rarely used default out of the way); `jmp QWORD PTR [rdi*8+.rodata]` is an **indirect jump**: it reads the target address from an array of eight-byte addresses and goes there. After it come the blocks for the cases, and each ends with its own `ret`. In Ghidra, the "Create Address Tables" analyzer ([Chapter 6](../06-working-in-ghidra/README.md)) finds the table and the decompiler shows a `switch`; if it does not, you have found a place where the analysis needs your help. For `sparse` the values are too far apart for a table, so the compiler compares them one by one:

<!-- run: python3 show.py sparse gcc-O2 -->
```text
    mov eax,0x2
    cmp edi,0x64
    je .L0
    mov eax,0x3
    cmp edi,0x1388
    je .L0
    xor eax,eax
    cmp edi,0x3
    sete al
.L0:
    ret
```

<!-- expect: python3 show.py dispatch gcc-O2 | grep -c 'jmp QWORD PTR' => 1 -->
<!-- expect: python3 show.py classify gcc-O2 | grep -c 'jmp' => 0 -->
<!-- expect: python3 show.py sparse gcc-O2 | grep -c 'cmp' => 3 -->

## 7.9 Structures, arrays and tables of function pointers

`get_y(p, i)` returns `p[i].y` for an array of `struct point { int x, y; }`:

<!-- run: python3 show.py get_y gcc-O2 -->
```text
    movsxd rsi,esi
    mov eax,DWORD PTR [rdi+rsi*8+0x4]
    ret
```

`[rdi+rsi*8+0x4]` is "base + index × 8 + 4": the 8 is `sizeof(struct point)` and the 4 is the offset of `y` (Book 1, Chapter 12). This is the signature of **an array of structures**: a scale equal to the structure's size and a constant offset for the field. When the size is not 1, 2, 4 or 8 the compiler first multiplies the index (`imul` or `lea`), as for the 52-byte `character` record of Book 1. Chapter 12 of this book (reconstructing data structures) builds on this recognition.

`apply(op, a, b)` calls one of three functions through a `static const` table of function pointers. At `-O2` the call becomes a *tail call through the table*:

<!-- run: python3 show.py apply gcc-O2 clang-O2 -->
```text
--- gcc-O2
    movsxd rdi,edi
    mov rax,QWORD PTR [rdi*8+.rodata]
    mov edi,esi
    mov esi,edx
    jmp rax
--- clang-O2
    movsxd rax,edi
    mov edi,esi
    mov esi,edx
    jmp QWORD PTR [rax*8+.rodata]
```

`jmp rax` or `jmp QWORD PTR [rax*8+.rodata]` after the arguments are shuffled into `edi` and `esi` is an **indirect call** of a function chosen by an index. The table is in `.rodata`; the three functions it points to are the candidates. In a C++ program the same shape is a virtual call.

## 7.10 Calls the compiler knows about

Compilers know the C library. They replace calls with something cheaper when the arguments are constants.

<!-- run: python3 show.py clear64 gcc-O0 gcc-O2 -->
```text
--- gcc-O0
    push rbp
    mov rbp,rsp
    sub rsp,0x10
    mov QWORD PTR [rbp-0x8],rdi
    mov rax,QWORD PTR [rbp-0x8]
    mov edx,0x40
    mov esi,0x0
    mov rdi,rax
    call memset
    leave
    ret
--- gcc-O2
    pxor xmm0,xmm0
    movups XMMWORD PTR [rdi],xmm0
    movups XMMWORD PTR [rdi+0x10],xmm0
    movups XMMWORD PTR [rdi+0x20],xmm0
    movups XMMWORD PTR [rdi+0x30],xmm0
    ret
```

At `-O0`, `memset(p, 0, 64)` is a call. At `-O2` it is four 16-byte stores of zero (`movups`), because the size is a constant. (For a much larger or unknown size the compiler would call `memset`, or use `rep stosb`, the instruction that stores `al` into `ecx` bytes starting at `rdi`.)

`hello_len` is `strlen("hello")`:

<!-- run: python3 show.py hello_len gcc-O2 -->
```text
    mov eax,0x5
    ret
```

The compiler counted the characters: `mov eax,0x5`. And `greet` is `printf("hello\n")`:

<!-- run: python3 show.py greet gcc-O0 gcc-O2 -->
```text
--- gcc-O0
    push rbp
    mov rbp,rsp
    mov edi,.rodata
    call puts
    pop rbp
    ret
--- gcc-O2
    mov edi,.rodata.str1.1
    jmp puts
```

A `printf` whose format string has no `%` and ends in a newline becomes **`puts`** (and `fputs`, `putchar` in the same way). So if you read `puts` in a binary the source may have said `printf`. The string is in `.rodata.str1.1` without its newline: `puts` adds it.

## 7.11 Compiler-added code: the stack protector and position-independent code

On Ubuntu, gcc turns on two protections by default, and you will see their code in most binaries you meet. We switch them off in the main builds so the listings stay short, and build one function with each on.

The **stack protector** (`-fstack-protector-strong`) puts a random "canary" value from `fs:0x28` between the buffer and the saved registers, and checks it before returning:

<!-- run: python3 show.py readline gcc-O2-ssp -->
```text
    sub rsp,0x28
    mov esi,0x10
    mov rdx,QWORD PTR fs:0x28
    mov QWORD PTR [rsp+0x18],rdx
    mov rdx,QWORD PTR [rip+stdin]
    mov rdi,rsp
    call fgets
    test rax,rax
    je .L0
    mov rdi,rsp
    call puts
.L0:
    mov rax,QWORD PTR [rsp+0x18]
    sub rax,QWORD PTR fs:0x28
    jne .L1
    add rsp,0x28
    ret
.L1:
    call __stack_chk_fail
```

`mov rdx,QWORD PTR fs:0x28` / `mov QWORD PTR [rsp+0x18],rdx` stores the canary after the buffer. At the end, `sub rax,QWORD PTR fs:0x28` compares it with the original, and `jne` leads to `call __stack_chk_fail`, which does not return. The signs: a read from `fs:0x28` at the start, the same read at the end, and a call to `__stack_chk_fail`. **Only functions with arrays or address-taken buffers have it**: of the functions of `patterns.c`, only `readline`.

<!-- expect: for f in $(nm out/gcc-O2-ssp/patterns.o | awk '$2 == "T" {print $3}'); do python3 show.py $f gcc-O2-ssp | grep -q 'fs:0x28' && echo $f; done => readline -->

**Position-independent code** lets the program be loaded at a random address. The default is `-fPIE`. A global is then addressed relative to the instruction pointer:

<!-- run: python3 show.py addr_g gcc-O2 gcc-O2-pie -->
```text
--- gcc-O2
    mov eax,g
    ret
--- gcc-O2-pie
    lea rax,[rip+g]
    ret
```

The non-PIE build puts the address of `g` straight into the instruction (`mov eax,g`: the linker will fill in a constant such as `0x404040`). The PIE build uses `lea rax,[rip+g]`: "the address of `g` is `rip` plus a distance that does not change when the program is moved". **`lea rax,[rip+X]` followed by use of `rax` is how a PIE binary takes the address of a global or a string.** The default `gcc` also starts each function with `endbr64` (the `-fcf-protection` feature, an instruction that does nothing on older processors); we turned it off in the main builds and [documentation exercise](#617-documentation-exercise) makes you find it.

## 7.12 Functions that nobody wrote

When you open a real program in Ghidra you find functions that are not in the source: some from the C runtime, some from the compiler. Here is a small whole program, [`samples/app.c`](samples/app.c), linked and not stripped:

<!-- run: nm exe/gcc-O2/app | grep -i ' t ' | awk '{print $3}' | sort -->
```text
check
deregister_tm_clones
_dl_relocate_static_pie
__do_global_dtors_aux
_fini
frame_dummy
_init
main
parse.constprop.0
register_tm_clones
_start
```

- `_start` is the true entry point of an ELF program: it sets up the stack and calls `__libc_start_main`, which calls `main` (Book 1, Chapter 10).
- `_init` and `_fini` hold start-up and shut-down code; `frame_dummy`, `register_tm_clones`, `deregister_tm_clones` and `__do_global_dtors_aux` are small routines of the C runtime start-up files (`crt*.o`) that every program linked by gcc contains. They are the same in every program: once you know them you can skip them.
- `_dl_relocate_static_pie` is another piece of the runtime (it applies relocations in a static PIE), present in these builds.
- **`parse.constprop.0` is the compiler's.** `parse` was called with the constant base 10 every time, so gcc made a *specialized clone* with the constant built in and renamed it: `.constprop` ("constant propagation"). The GCC manual's section on function cloning lists other suffixes (`.isra` for a clone with unused or by-reference arguments simplified, `.part` for a function split in two and `.cold` for the unlikely half); this program did not produce them, and I did not reproduce them in the chapter.

When the program is stripped none of these names exists, and Ghidra calls the functions `FUN_0040xxxx`. The names above are one reason to learn the shapes of the runtime functions: they are never worth your time, and every minute spent on `frame_dummy` is wasted.

## 7.13 The Microsoft x64 convention in compiler output

Everything above is System V code. A Windows program calls functions differently ([Book 1, Chapter 28](../../../book_001/chapters/28-uefi/README.md) explained the convention for UEFI): the first four integer arguments are in `rcx`, `rdx`, `r8` and `r9`, the caller reserves 32 bytes of **shadow space** above the return address, and further arguments go on the stack above it. `call5` calls a function with five arguments. This is **clang's** output for the Windows target (`--target=x86_64-pc-windows-msvc`); I have no Microsoft compiler here, so this is the convention shown by one compiler, not what `cl.exe` emits:

<!-- run: python3 show.py call5 clang-msvc -->
```text
    sub rsp,0x28
    mov DWORD PTR [rsp+0x20],0x5
    mov ecx,0x1
    mov edx,0x2
    mov r8d,0x3
    mov r9d,0x4
    call f5
    add rsp,0x28
    ret
```

`sub rsp,0x28` is 32 bytes of shadow space plus 8 so that the stack is 16-byte aligned at the call. The fifth argument is stored at `[rsp+0x20]`, right above the shadow space. The first four are in `ecx`, `edx`, `r8d`, `r9d`. Compare with `add3`, whose three arguments are already in `ecx`, `edx` and `r8d`:

<!-- run: python3 show.py add3 clang-msvc -->
```text
    lea eax,[rcx+rdx*1]
    add eax,r8d
    ret
```

*From Microsoft's documentation, not run here:* Microsoft's compiler differs from gcc and clang in some recognizable habits: it fills the gaps between functions with `int 3` bytes (`0xCC`) rather than `nop`s, its stack protector (`/GS`) reads a global `__security_cookie` rather than `fs:0x28`, and its debug (`/Od`) builds spill the four argument registers to the shadow space. Chapter 16 returns to PE files; Chapters 19 to 23 are the Windows chapters, and they are written from the documentation until a Windows machine is available to test on.

## 7.14 The decompiler, and why it does not match the source

Now the same function, `sum_to`, as Ghidra shows it after the compiler's work. The programs `exe/*/lv` link `patterns.c` with a tiny `main`. At `-O0`:

<!-- run: ../../tools/ghidra.sh exe/gcc-O0/lv decompile sum_to -->
```text
int sum_to(int param_1)

{
  int local_10;
  int local_c;

  local_c = 0;
  for (local_10 = 0; local_10 < param_1; local_10 = local_10 + 1) {
    local_c = local_c + local_10;
  }
  return local_c;
}
```

That is close to the source: the loop is a `for`; the locals have invented names. At `gcc -O2` (the loop unrolled by two):

<!-- run: ../../tools/ghidra.sh exe/gcc-O2/lv decompile sum_to -->
```text
int sum_to(uint param_1)

{
  uint uVar1;
  int iVar2;

  if ((int)param_1 < 1) {
    return 0;
  }
  uVar1 = 0;
  iVar2 = 0;
  if (((param_1 & 1) == 0) || (uVar1 = 1, param_1 != 1)) {
    do {
      iVar2 = iVar2 + 1 + uVar1 * 2;
      uVar1 = uVar1 + 2;
    } while (param_1 != uVar1);
  }
  return iVar2;
}
```

The source had a single, simple loop. The decompiler's output has a special case for an odd count, two assignments in one pass and `uVar1 * 2`: it is describing the machine code faithfully, and the machine code is no longer the loop you wrote. And at `clang -O2`:

<!-- run: ../../tools/ghidra.sh exe/clang-O2/lv decompile sum_to -->
```text
int sum_to(int param_1)

{
  if (param_1 < 1) {
    return 0;
  }
  return param_1 + (int)((ulong)(param_1 - 2) * (ulong)(param_1 - 1) >> 1) + -1;
}
```

No loop. The decompiler recovered the closed form from the multiplication and the shift. **The decompiler is not undoing the compiler. It is describing the machine code in C-like syntax.** Three practical rules follow:
1. Judge the structure (loops, branches, calls) by comparing the decompiler's output with the disassembly, as in Chapter 6, especially at `-O2` and above.
2. Expect the source's variables to be missing: `local_10` and `iVar1` are Ghidra's, and the types are guesses (`uint`, `undefined8`).
3. Expect inlined callees to appear inside their callers and tail-called functions to look like returns.

## 7.15 Guided exercises

Build first: `make`. `show.py` is the way to read code; `check_ch07.py` in `exercises/solutions/ch07/` re-derives every answer.

1. **Four unknown functions.** [`samples/mystery.c`](samples/mystery.c) holds `m1` to `m4`; read their code with `show.py m1 gcc-O2 clang-O2` (and `-O0` if you need it) and write the C for each. Then prove your C does the same thing as the original for a few million inputs.
2. **The closed form.** `clang -O2` replaced the loop of `sum_to` by `n + (n-1)(n-2)/2 - 1`. Check with a program of your own that this equals the loop's result for every `n` from 1 to 100000, and find out what happens to the *C* version of the formula for larger `n` (the loop wraps around at 32 bits; does the formula?).
3. **Count the protectors.** Which functions of `patterns.c` get a stack protector when it is built with `-fstack-protector-strong`, and which with `-fstack-protector-all`? Explain the difference.
4. **When does a switch become a table?** Add case values to `classify` until gcc's `-O2` build stops using a table lookup. Report the values and the code you see.
5. **A seventh argument.** In `win.c`, add `call7` that calls a function with seven integer arguments. Predict the frame size and where the 5th, 6th and 7th arguments go, then check it in clang's output.
6. **Read the decompiler.** Decompile `get_y` and `apply` from `exe/gcc-O2/lv` with `ghidra.sh`. What does the decompiler show for the `apply` call, and what would you have to do in Ghidra to recover the three functions in the table?

## 7.16 Independent challenge

[`samples/challenge.c`](samples/challenge.c) has three functions, `c1`, `c2` and `c3`, compiled at five levels by both compilers (`out/*/challenge.o`). Without opening the source, recover each function and write **one paragraph per function** in the style of an investigation report ([Chapter 6](../06-working-in-ghidra/README.md)): what you saw, what you concluded, and how you checked. Your C for each must agree with the original on every input you test, including the edges (`0`, `1`, `0xffffffff`, negative numbers, an array of length 1).

## 7.17 Documentation exercise

Every function in the default gcc build starts with `endbr64`. Find the option that controls this in the GCC manual (`info gcc` or the online manual), say what the instruction is for (the Intel SDM entry for `ENDBR64`), and verify by experiment that compiling `tail` with and without `-fcf-protection=none` adds or removes exactly that instruction.

## 7.18 Summary

- A binary shows what a compiler decided, not what a programmer wrote. The same source gives different code with a different compiler, version or flag, so recognize patterns and test predictions.
- `-O0`: every variable in a stack slot, `push rbp` / `mov rbp,rsp`, many loads and stores. `-O2`: registers, no frame pointer, constants folded, dead code gone.
- Multiplication by a constant is `lea`/`shl`/`sub`; division by a constant is a multiplication by a magic number and a shift (never `div`); signed forms add a sign correction.
- Inlining deletes functions; tail calls turn `call`/`ret` into `jmp`; loops may be unrolled, vectorized (`xmm` registers and a scalar tail) or replaced by a closed form.
- A `switch` becomes a compare chain, a table of constants, or a jump table with an indirect `jmp`; a table of function pointers gives an indirect call.
- `printf` of a constant string becomes `puts`; `memset` and `strlen` of constants disappear; the stack protector reads `fs:0x28` and calls `__stack_chk_fail`; PIE code uses `lea reg,[rip+X]`.
- Runtime functions (`_start`, `frame_dummy` ...) and compiler clones (`.constprop`) are not the program's own code.
- The Microsoft x64 convention puts four arguments in `rcx`, `rdx`, `r8`, `r9` and reserves 32 bytes of shadow space.
- The decompiler describes the machine code; compare it with the disassembly, especially at `-O2`.

## 7.19 What to carry forward

Chapter 8 (static analysis) and Chapter 11 (recovering functions) use these patterns constantly: a stripped, optimized binary is mostly the patterns of this chapter, and recognizing them is how you skip to the code that matters.
