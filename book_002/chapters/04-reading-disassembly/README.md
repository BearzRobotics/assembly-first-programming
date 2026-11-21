# Chapter 4 — Reading Disassembly

**Prerequisites:** [Book 1, Chapter 9](../../../book_001/chapters/09-functions/README.md) (functions, the stack, the System V AMD64 calling convention) and [Book 1's Appendix C](../../../book_001/appendices/C-registers-flags-abi.md); [Book 1, Chapter 5](../../../book_001/chapters/05-decisions-and-flags/README.md) (flags and jumps); [Book 1 Appendix B §B.9](../../../book_001/appendices/B-assembler-quick-reference.md) (Intel and AT&T syntax). Book 2, Chapter 3 (which file is this?).

**By the end of this chapter you can:**
- Produce a disassembly with `objdump` or `llvm-objdump`, in either syntax, and say what each column is.
- Read one function from its first instruction to its `ret`: the **frame**, the **arguments** as the callee sees them, the **locals**, the **result**.
- Recognize what **compilers write** for decisions, loops, arithmetic, `switch` statements and calls, and say what source could have produced it.
- Follow a call through the **PLT** and **GOT** to a library function.
- Find `main` in a **stripped** program from its start-up code.
- Annotate a disassembly by hand, and then check your reading against the source.
- Say what a disassembly **cannot** tell you.

<!-- diagrams: 4 -->

## 4.1 What a disassembler gives you

A disassembler reads bytes that are machine code and prints the instructions they encode. It does not know where the programmer's functions begin; it does not know the names of variables or the types of values; and the *same bytes* can be read as different instructions from different starting points. What you get back is **fact about the instructions** and **nothing else**. Everything else in this chapter ("this is a loop", "that variable is a counter") is **inference**, and the discipline of reverse engineering is keeping the two apart: write down what the instruction *does*, and mark what you *think it means*.

The lab program is [`samples/funcs.c`](samples/funcs.c). It has six small functions and a `main` that calls them and prints the results. **For now, do not read the source**: the point of the chapter is to work out what the functions do from the machine code, and the source is the answer key that §4.3 onward reveals a function at a time. The program's output tells us what it does, though:

<!-- run: ./out/funcs_o0 -->
```text
$ ./out/funcs_o0
sum_to(10) = 55
max3(4, 9, 2) = 9
classify(-5) = -1
scale(6) = 67
day_name(2) = Wed
count_char("banana", 'a') = 3
```

I built it several ways (the `Makefile` has the commands):

| Binary | Compiler options | Why |
|---|---|---|
| `out/funcs_o0` | `-O0`, fixed addresses (`-no-pie`), no CET marker, no unwind tables, no stack protector | the **simplest** code to read: the compiler does no optimization, and does not add the extras |
| `out/funcs_o1` | the same with `-O1` | what **optimized** code looks like |
| `out/funcs_default` | `gcc -O0`, nothing else | what an Ubuntu build gives you by default: position-independent, with a marker instruction at the start of each function (§4.8) |
| `out/funcs_o1_stripped` | `out/funcs_o1`, with `strip` | a program with **no names**: the situation you will usually be in |

## 4.2 Getting a disassembly

`objdump -d` disassembles the code sections of a file, and `-M intel` asks for Intel syntax (the default is AT&T, the syntax the GNU tools grew up with: Book 1's Appendix B §B.9 has the translation rules). `--no-show-raw-insn` leaves out the bytes. I wrapped that in a small script, [`show.sh`](show.sh), that prints one function:

<!-- run: ./show.sh out/funcs_o0 sum_to | head -8 -->
```text
$ ./show.sh out/funcs_o0 sum_to | head -8
0000000000401126 <sum_to>:
  401126:       push   rbp
  401127:       mov    rbp,rsp
  40112a:       mov    DWORD PTR [rbp-0x14],edi
  40112d:       mov    DWORD PTR [rbp-0x4],0x0
  401134:       mov    DWORD PTR [rbp-0x8],0x1
  40113b:       jmp    401147 <sum_to+0x21>
  40113d:       mov    eax,DWORD PTR [rbp-0x8]
```

The columns: the **address** of each instruction, then the instruction in Intel order (the *destination first*: `mov rbp,rsp` puts `rsp` into `rbp`). A jump or a call also shows its target, as an address and, when the file has symbols, the name and offset (`<sum_to+0x21>`). Leave the raw bytes in and you see the **encoding**:

<!-- run: objdump -d -M intel out/funcs_o0 | awk '$NF=="<sum_to>:"{p=1} p{print} p&&/^$/{exit}' | head -5 | expand -->
```text
$ objdump -d -M intel out/funcs_o0 | awk '$NF=="<sum_to>:"{p=1} p{print} p&&/^$/{exit}' | head -5 | expand
0000000000401126 <sum_to>:
  401126:       55                      push   rbp
  401127:       48 89 e5                mov    rbp,rsp
  40112a:       89 7d ec                mov    DWORD PTR [rbp-0x14],edi
  40112d:       c7 45 fc 00 00 00 00    mov    DWORD PTR [rbp-0x4],0x0
```

The instruction `mov rbp,rsp` is the three bytes `48 89 e5`, and `mov DWORD PTR [rbp-0x14],edi` is three too (`89 7d ec`). x86 instructions are **between 1 and 15 bytes long**, which is why a disassembler must begin at the right place: start one byte late and every instruction after it is read wrongly. The listing above does not have that problem because the function's start is known from the symbol table.

The same function in AT&T syntax, so that you can read either:

<!-- run: ./show.sh out/funcs_o0 sum_to att | head -8 -->
```text
$ ./show.sh out/funcs_o0 sum_to att | head -8
0000000000401126 <sum_to>:
  401126:       push   %rbp
  401127:       mov    %rsp,%rbp
  40112a:       mov    %edi,-0x14(%rbp)
  40112d:       movl   $0x0,-0x4(%rbp)
  401134:       movl   $0x1,-0x8(%rbp)
  40113b:       jmp    401147 <sum_to+0x21>
  40113d:       mov    -0x8(%rbp),%eax
```

The differences you will meet: the operands are in the **opposite order** (source first); registers carry a `%` and constants a `$`; memory operands are written `offset(base)`, so `[rbp-0x14]` is `-0x14(%rbp)`; and the size is a suffix on the mnemonic (`movl` for a 4-byte move) instead of a `DWORD PTR` in the operand. LLVM's disassembler gives a third look at the same thing (it puts spaces around the operators inside the brackets):

<!-- run: ./show.sh out/funcs_o0 sum_to llvm | head -5 -->
```text
$ ./show.sh out/funcs_o0 sum_to llvm | head -5

0000000000401126 <sum_to>:
  401126:       push    rbp
  401127:       mov     rbp, rsp
  40112a:       mov     dword ptr [rbp - 0x14], edi
```

> **Look it up.** The Intel *Software Developer's Manual*, volume 2, is the authority on what each instruction does and how it is encoded: look up `MOV` and read the table of opcodes (`89 /r` is "move a register into a register or memory": that is the `89` above). The manual is [Intel's own](https://www.intel.com/content/www/us/en/developer/articles/technical/intel-sdm.html), and AMD's *Architecture Programmer's Manual*, volume 3, says the same things about the AMD64 instructions. When a disassembler and a manual disagree, trust the manual.

## 4.3 One function, start to end: `sum_to`

Here is the first function again, with each instruction explained. I wrote this **before** looking at the source, from the listing alone; the file is [`annotated/sum_to_O0.txt`](annotated/sum_to_O0.txt), and the test checks that every instruction in it is really in the binary.

<!-- listing: annotated/sum_to_O0.txt:1-16 -->
```text
sum_to:
  401126: push   rbp                      ; save the caller's frame pointer
  401127: mov    rbp,rsp                  ; rbp = this function's frame (locals are [rbp-N])
  40112a: mov    DWORD PTR [rbp-0x14],edi ; the argument edi is kept at [rbp-0x14]: call it n
  40112d: mov    DWORD PTR [rbp-0x4],0x0  ; [rbp-0x4] = 0: a total that starts at zero: call it s
  401134: mov    DWORD PTR [rbp-0x8],0x1  ; [rbp-0x8] = 1: a counter that starts at one: call it i
  40113b: jmp    401147                   ; jump to the TEST first (it is at the bottom)
  40113d: mov    eax,DWORD PTR [rbp-0x8]  ; --- loop body --- eax = i
  401140: add    DWORD PTR [rbp-0x4],eax  ; s += i
  401143: add    DWORD PTR [rbp-0x8],0x1  ; i += 1
  401147: mov    eax,DWORD PTR [rbp-0x8]  ; --- the test --- eax = i
  40114a: cmp    eax,DWORD PTR [rbp-0x14] ; compare i with n
  40114d: jle    40113d                   ; signed "less or equal": i <= n: run the body again
  40114f: mov    eax,DWORD PTR [rbp-0x4]  ; the result goes in eax: return s
  401152: pop    rbp                      ; restore the caller's frame pointer
  401153: ret                             ; return to the caller
```

A few things to take from it.

**The frame.** `push rbp; mov rbp,rsp` at the start and `pop rbp; ret` at the end is the classic **frame pointer** pattern: `rbp` marks a fixed point in the function's stack frame, and the locals are at fixed distances from it, `[rbp-0x4]` and so on. Any function that begins this way was most likely compiled without optimization (or with `-fno-omit-frame-pointer`); optimizing compilers usually drop it and address the locals from `rsp`, and §4.12 shows that.

**The argument.** The System V convention passes the first integer argument in `edi` (the 32-bit half of `rdi`; Book 1, Appendix C). The very first thing the function does with it is **store it into the frame**, because at `-O0` the compiler keeps every variable in memory.

**The loop.** There is no `loop` instruction; a loop is a **backward jump**: the `jle` at `40114d` goes to `40113d`. The `jmp` at `40113b` jumps *forward over the body* to the test, so the test is at the bottom, and the loop is "jump to the test; if true, run the body; test again". A compiler writes a `for` loop this way so that the loop needs one jump per pass, not two.

**The result.** An `int` result goes back in `eax`. Before the `ret` the function loads the variable at `[rbp-0x4]` into `eax`. That variable starts at 0 and has the loop counter added to it: it is the running total.

Now the source:

```c
NOINLINE int sum_to(int n) {
    int s = 0;
    for (int i = 1; i <= n; i++)
        s += i;
    return s;
}
```

(`NOINLINE` is an attribute that keeps the compiler from merging the function into its caller; the rest is what you would guess.) Look at what the annotation got right and what it could not know: the names `n`, `s` and `i` were guessed from how the variables are used, and the compiler discarded the originals. The **signedness** of `i <= n` came from the jump instruction: `jle` is a *signed* comparison (`jbe` would be the unsigned one), and nothing else in the machine code says whether `n` is an `int` or an `unsigned`.

## 4.4 The calling convention, from the callee's side

You met the System V AMD64 convention in Book 1 as the one **making** the call. Reading disassembly turns it around: you are in the callee, and you have to work out what arrived. The arguments, in order, come in `rdi`, `rsi`, `rdx`, `rcx`, `r8`, `r9` (more go on the stack); a result goes back in `rax` (or `xmm0` for a floating-point value); and the callee must preserve `rbx`, `rbp` and `r12`–`r15`. So the **first instructions of a function tell you what it expects**: any register in that list that the function reads before writing is an argument.

<!-- run: ./show.sh out/funcs_o0 max3 | head -9 -->
```text
$ ./show.sh out/funcs_o0 max3 | head -9
0000000000401154 <max3>:
  401154:       push   rbp
  401155:       mov    rbp,rsp
  401158:       mov    DWORD PTR [rbp-0x14],edi
  40115b:       mov    DWORD PTR [rbp-0x18],esi
  40115e:       mov    DWORD PTR [rbp-0x1c],edx
  401161:       mov    eax,DWORD PTR [rbp-0x14]
  401164:       mov    DWORD PTR [rbp-0x4],eax
  401167:       mov    eax,DWORD PTR [rbp-0x18]
```

`max3` copies `edi`, `esi` and `edx` into three stack slots: **three arguments**, all of type `int` (32-bit registers). Two details that surprise people:

- There is **no `sub rsp, N`** to make room. This function calls no other function (it is a **leaf**), and the System V ABI guarantees the 128 bytes **below** `rsp` (the **red zone**) are not touched by signal handlers or the kernel, so a leaf function may keep its locals there without moving `rsp`. A function that does make calls (such as `main`, below) subtracts from `rsp` first.
- The slots are at `[rbp-0x14]`, `[rbp-0x18]`, `[rbp-0x1c]`, and the local `m` at `[rbp-0x4]`: the compiler chooses the layout, not the programmer, and there is a gap between. Do not expect the offsets to be neat.

```text
   higher addresses
   +----------------------------+
   | return address             |   pushed by the caller's  call
   +----------------------------+
   | saved rbp                  |   <-- rbp  (after  push rbp ; mov rbp,rsp ;  rsp has the same value here)
   +----------------------------+
   | local m       [rbp-0x04]   |
   |   (unused)                 |
   | copy of a     [rbp-0x14]   |   edi, spilled at the start
   | copy of b     [rbp-0x18]   |   esi
   | copy of c     [rbp-0x1c]   |   edx
   +----------------------------+   all of these lie BELOW rsp: the "red zone"
   lower addresses
```

## 4.5 Decisions: compare and jump

A decision is a **compare** followed by a **conditional jump**. The compare (`cmp`, or `test`) sets flags; the jump reads them (Book 1, Chapter 5). What is easy to forget is that the compiler jumps **over** the code of the `if`, so the condition in the jump is the **opposite** of the one in the source:

<!-- run: ./show.sh out/funcs_o0 classify -->
```text
$ ./show.sh out/funcs_o0 classify
0000000000401188 <classify>:
  401188:       push   rbp
  401189:       mov    rbp,rsp
  40118c:       mov    DWORD PTR [rbp-0x4],edi
  40118f:       cmp    DWORD PTR [rbp-0x4],0x0
  401193:       jns    40119c <classify+0x14>
  401195:       mov    eax,0xffffffff
  40119a:       jmp    4011ae <classify+0x26>
  40119c:       cmp    DWORD PTR [rbp-0x4],0x0
  4011a0:       jne    4011a9 <classify+0x21>
  4011a2:       mov    eax,0x0
  4011a7:       jmp    4011ae <classify+0x26>
  4011a9:       mov    eax,0x1
  4011ae:       pop    rbp
  4011af:       ret
```

Read it as four steps: `cmp [rbp-0x4],0` with `jns` ("jump if **not sign**", i.e. the value is not negative) skips the `x < 0` case; the next `cmp` with `jne` skips the `x == 0` case; the three `mov eax, ...` instructions are the three results (`0xffffffff` is -1 in 32 bits) and the `jmp` after each goes to the `pop rbp` at the end. Source and jump are opposites: `if (x < 0) return -1;` becomes "jump away if `x >= 0`" (`jns`).

| In the source | The jump the compiler writes (skips the body) | Signed or unsigned |
|---|---|---|
| `if (a > b)` | `jle` | signed |
| `if (a < b)` | `jge` | signed |
| `if (a == b)` | `jne` | either |
| `if (a < b)` on `unsigned` | `jae` | unsigned (`jb`, `jae`, `ja`, `jbe`) |
| `if (x < 0)` | `jns` | sign flag |

The **signed** family (`jl`, `jle`, `jg`, `jge`) and the **unsigned** family (`jb`, `jbe`, `ja`, `jae`) are how you recover a variable's signedness from a disassembly: there is no other place the type is kept.

At `-O1` the compiler often avoids the branch altogether. `max3` becomes:

<!-- run: ./show.sh out/funcs_o1 max3 -->
```text
$ ./show.sh out/funcs_o1 max3
0000000000401173 <max3>:
  401173:       cmp    esi,edx
  401175:       cmovl  esi,edx
  401178:       cmp    esi,edi
  40117a:       mov    eax,edi
  40117c:       cmovge eax,esi
  40117f:       ret
```

`cmovl` and `cmovge` are **conditional moves**: they copy only if the flag condition holds. Two compares, two conditional moves, no jump: the result of a comparison chooses a *value* without changing the flow of control. Another compiler habit is `setcc`, which turns a flag into 0 or 1; the next example uses `sete al`.

## 4.6 Arithmetic the compiler writes

Multiplication by a constant is almost never an `imul` in compiled code. `scale(x)` computes `x * 10 + 7`. At `-O0` it is:

<!-- run: ./show.sh out/funcs_o0 scale -->
```text
$ ./show.sh out/funcs_o0 scale
00000000004011b0 <scale>:
  4011b0:       push   rbp
  4011b1:       mov    rbp,rsp
  4011b4:       mov    DWORD PTR [rbp-0x4],edi
  4011b7:       mov    edx,DWORD PTR [rbp-0x4]
  4011ba:       mov    eax,edx
  4011bc:       shl    eax,0x2
  4011bf:       add    eax,edx
  4011c1:       add    eax,eax
  4011c3:       add    eax,0x7
  4011c6:       pop    rbp
  4011c7:       ret
```

Reading it: `edx` is `x`; `eax = x` shifted left by 2 is `x * 4`; adding `x` gives `x * 5`; `add eax,eax` doubles it to `x * 10`; then add 7. At `-O1`, the compiler uses an instruction made for **addresses** but happy to do arithmetic:

<!-- run: ./show.sh out/funcs_o1 scale -->
```text
$ ./show.sh out/funcs_o1 scale
0000000000401190 <scale>:
  401190:       lea    eax,[rdi+rdi*4]
  401193:       lea    eax,[rax+rax*1+0x7]
  401197:       ret
```

`lea eax,[rdi+rdi*4]` computes `rdi + rdi*4` = `x * 5` and puts the *result of the address calculation* in `eax`, **without touching memory and without changing any flag**. The second `lea` computes `rax + rax*1 + 7` from that result: `(x * 5) * 2 + 7`. Whenever you see a `lea` whose "address" is not a place anything will read, it is arithmetic. (`lea` computes `base + index*scale + displacement` with the scale 1, 2, 4 or 8, which is why the constants 3, 5 and 9 are easy and a multiply by 10 takes two instructions.)

> **Look it up.** In the Intel manual's `LEA` entry, find the sentence that says what `LEA` does to the flags. The documentation exercise (§4.15) asks you to verify it by experiment.

## 4.7 Switch statements and jump tables

`day_name` returns a string for 0 to 6. At `-O0` the compiler produces a long chain of comparisons (try `./show.sh out/funcs_o0 day_name`). At `-O1` it builds a **jump table**:

<!-- run: ./show.sh out/funcs_o1 day_name | head -4 -->
```text
$ ./show.sh out/funcs_o1 day_name | head -4
0000000000401198 <day_name>:
  401198:       cmp    edi,0x6
  40119b:       ja     4011ca <day_name+0x32>
  40119d:       mov    edi,edi
```

Three instructions are the idiom. `cmp edi,0x6; ja default` is the **range check**: an unsigned compare, so a negative value (a huge unsigned number) is also sent to the default. Then `jmp QWORD PTR [rdi*8+0x402088]` is an **indirect jump**: it loads an 8-byte address from a table that starts at `0x402088`, indexed by the case number, and jumps to it. The table is data, in `.rodata`. [`jumptable.py`](jumptable.py) reads it for you:

<!-- run: python3 jumptable.py out/funcs_o1 0x402088 7 -->
```text
$ python3 jumptable.py out/funcs_o1 0x402088 7
case 0: jumps to 0x4011a6
case 1: jumps to 0x4011d0
case 2: jumps to 0x4011ac
case 3: jumps to 0x4011b2
case 4: jumps to 0x4011b8
case 5: jumps to 0x4011be
case 6: jumps to 0x4011c4
```

Case 0 jumps to `0x4011a6`, which is the code that returns the first string; case 1 to `0x4011d0`, and so on. When a jump table appears, you have recovered the structure of a `switch` and the number of its cases (7 here, from the `cmp edi,6`).

In a **position-independent** build (the default), the table holds 4-byte **offsets** relative to the table's own address, not absolute addresses, because absolute addresses would have to be patched when the program is loaded. The jump is then written as a short sequence:

<!-- run: ./show.sh out/funcs_default_o1 day_name | sed -n '1,9p' -->
```text
$ ./show.sh out/funcs_default_o1 day_name | sed -n '1,9p'
00000000000011c4 <day_name>:
    11c4:       endbr64
    11c8:       cmp    edi,0x6
    11cb:       ja     1210 <day_name+0x4c>
    11cd:       mov    edi,edi
    11cf:       lea    rdx,[rip+0xeae]        # 2084 <_IO_stdin_used+0x84>
    11d6:       movsxd rax,DWORD PTR [rdx+rdi*4]
    11da:       add    rax,rdx
    11dd:       notrack jmp rax
```

`lea rdx,[rip+0xeae]` gets the table's address, `movsxd rax,DWORD PTR [rdx+rdi*4]` loads a signed 4-byte offset, `add rax,rdx` makes it an address and `notrack jmp rax` jumps (`notrack` is a prefix for the CET control-flow protection: it matters only to the processor). The first instruction, `endbr64`, is the marker mentioned in §4.8.

## 4.8 Constants, strings, and the default build

The `main` function loads **addresses of strings** into `rdi`, the first argument of `printf`:

<!-- run: ./show.sh out/funcs_o0 main | sed -n '8,12p' -->
```text
$ ./show.sh out/funcs_o0 main | sed -n '8,12p'
  4012a0:       call   401126 <sum_to>
  4012a5:       mov    esi,eax
  4012a7:       mov    edi,0x402028
  4012ac:       mov    eax,0x0
  4012b1:       call   401030 <printf@plt>
```

`mov edi,0x402028` is not a number but an address in the program's read-only data. Look at what is there:

<!-- run: strings -t x out/funcs_o0 | grep -E ' (sum_to|max3)\(' -->
```text
$ strings -t x out/funcs_o0 | grep -E ' (sum_to|max3)\('
   2028 sum_to(10) = %d
   2039 max3(4, 9, 2) = %d
```

`strings -t x` prints the offsets in hexadecimal. The file offset `2028` is the address `0x402028` (this program is loaded at `0x400000` and `.rodata` follows its code in the file at the same distance), so the first string is `"sum_to(10) = %d\n"`. That is how you connect a number in the code to a string in the data. A common first step in an investigation is to list the strings and look for the code that uses each one: the strings are the program's own words.

Notice too `mov eax,0x0` just before each `call printf`. `printf` takes a variable number of arguments, and the System V ABI says `al` must hold the number of vector registers that carry arguments (zero here): [Book 1, Chapter 25](../../../book_001/chapters/25-c-ffi/README.md) found out the hard way what happens if it is wrong.

**The default build looks a little different.** Compare the start of `sum_to` in the default build:

<!-- run: ./show.sh out/funcs_default sum_to | head -4 -->
```text
$ ./show.sh out/funcs_default sum_to | head -4
0000000000001149 <sum_to>:
    1149:       endbr64
    114d:       push   rbp
    114e:       mov    rbp,rsp
```

An extra first instruction, `endbr64`: the four-byte marker (`f3 0f 1e fa`) used by **CET indirect branch tracking**. On a processor that enforces it, an indirect jump or call may only land on an `endbr64`; on one that does not, it executes as a no-op. Ubuntu turns it on by default. You will see it at the start of every function that could be called indirectly. The addresses are small (`1149` and not `401126`) because the default build is a **PIE**: it is loaded at a different address each run, and the instructions inside use `rip`-relative addressing (`lea rax,[rip+0xd2b]` instead of `mov edi,0x402028`). Neither difference changes what a function *does*, and reading the clean build first is how you learn to ignore them.

## 4.9 Calls, the PLT and the GOT

`call 401126 <sum_to>` is a direct call to another function in the program. `call 401030 <printf@plt>` is a call into a **stub**. The program does not know where `printf` is in memory: it lives in the C library, which the dynamic loader places somewhere at run time. The program's call goes to a stub in the **PLT** (procedure linkage table), which jumps through a slot in the **GOT** (global offset table) that the loader fills in:

```text
  main:   call  printf@plt
                   |
                   v
  .plt:   printf@plt:   jmp  [GOT slot for printf]  ---+
                                                        |    first call: the slot still holds the
          push 0 ; jmp PLT0  (the resolver)  <----------+    address of the "push 0" next to it,
                   |                                         so control falls into the RESOLVER
                   v
          ld.so finds printf in libc.so.6, writes its real address
          into the GOT slot, and jumps there;
          every later call:  jmp [slot]  goes straight to printf in libc
```

You can see all three pieces. The stub:

<!-- run: ./show.sh out/funcs_o0 printf@plt -->
```text
$ ./show.sh out/funcs_o0 printf@plt
0000000000401030 <printf@plt>:
  401030:       jmp    QWORD PTR [rip+0x2fca]        # 404000 <printf@GLIBC_2.2.5>
  401036:       push   0x0
  40103b:       jmp    401020 <_init+0x20>
```

The relocation that says which GOT slot belongs to which function:

<!-- run: readelf -rW out/funcs_o0 | grep JUMP_SLOT -->
```text
$ readelf -rW out/funcs_o0 | grep JUMP_SLOT
0000000000404000  0000000200000007 R_X86_64_JUMP_SLOT     0000000000000000 printf@GLIBC_2.2.5 + 0
```

And the slot **before** the first call and **after** it, read from a running process with the debugger in batch mode (`gdb -batch -ex ...`; the slot is at `0x404000`):

<!-- run: gdb -batch -ex "break main" -ex run -ex "x/gx 0x404000" out/funcs_o0 2>&1 | grep '^0x404000' | expand -->
```text
$ gdb -batch -ex "break main" -ex run -ex "x/gx 0x404000" out/funcs_o0 2>&1 | grep '^0x404000' | expand
0x404000 <printf@got.plt>:      0x0000000000401036
```

Before the first call it holds `0x401036`: the address of the `push 0` instruction inside the stub, which is why the first call falls through into the resolver. After the first `printf` has run:

<!-- run: gdb -batch -ex "break *0x40132d" -ex run -ex "info symbol *(long*)0x404000" out/funcs_o0 2>&1 | tail -1 -->
```text
$ gdb -batch -ex "break *0x40132d" -ex run -ex "info symbol *(long*)0x404000" out/funcs_o0 2>&1 | tail -1
printf in section .text of /usr/lib/x86_64-linux-gnu/libc.so.6
```

the slot holds an address *inside `libc.so.6`*. (An Ubuntu default build links with `BIND_NOW`, so every slot is filled when the program starts and the lazy path never runs; this clean build is not. Book 2 Chapter 17 comes back to this, with the dynamic loader.) In disassembly the rule is simple: **a `call X@plt` is a call to a library function named X**. A stripped program still names its imports, because the dynamic symbol table cannot be stripped.

## 4.10 Finding `main` in a program with no names

`out/funcs_o1_stripped` has no `main` for you to look up:

<!-- run: nm out/funcs_o1_stripped -->
```text
$ nm out/funcs_o1_stripped
nm: out/funcs_o1_stripped: no symbols
```

But it has an **entry point**, and the entry point is always the C runtime's `_start`. In the unstripped build:

<!-- run: ./show.sh out/funcs_o0 _start | sed -n '1,14p' -->
```text
$ ./show.sh out/funcs_o0 _start | sed -n '1,14p'
0000000000401040 <_start>:
  401040:       endbr64
  401044:       xor    ebp,ebp
  401046:       mov    r9,rdx
  401049:       pop    rsi
  40104a:       mov    rdx,rsp
  40104d:       and    rsp,0xfffffffffffffff0
  401051:       push   rax
  401052:       push   rsp
  401053:       xor    r8d,r8d
  401056:       xor    ecx,ecx
  401058:       mov    rdi,0x40128c
  40105f:       call   QWORD PTR [rip+0x2f73]        # 403fd8 <__libc_start_main@GLIBC_2.34>
  401065:       hlt
```

(The `endbr64` at the start is there because the C library was built with CET, even though our program was not.) The code arranges its registers, and the call to **`__libc_start_main`** takes **its first argument, `main`**, in `rdi`: `mov rdi,0x40128c` right before the call. In this build `0x40128c` is `main`, as `nm` confirms:

<!-- run: nm out/funcs_o0 | grep ' main$' -->
```text
$ nm out/funcs_o0 | grep ' main$'
000000000040128c T main
```

The next two arguments are the ones the start-up code has collected: `rsi` is `argc` (popped off the stack) and `rdx` is `argv` (the stack pointer, after the pop). `ecx` and `r8d` are zeroed and `r9` receives the value the dynamic loader left in `rdx`; this book does not need those three. The method does not depend on names, so it works on the stripped program. [`findmain.py`](findmain.py) does the search:

<!-- run: python3 findmain.py out/funcs_o1_stripped -->
```text
$ python3 findmain.py out/funcs_o1_stripped
entry point 0x401040; main is at 0x401220
```

and a check against the unstripped build of the same code:

<!-- run: nm out/funcs_o1 | grep ' main$' -->
```text
$ nm out/funcs_o1 | grep ' main$'
0000000000401220 T main
```

For a **position-independent** program the instruction is `lea rdi,[rip+...]` instead of `mov rdi,...`, and the tool reads the address that `objdump` writes after the `#`. (`findmain.py out/funcs_default` finds `0x12d7`, which `nm` confirms.) <!-- expect: python3 findmain.py out/funcs_default => 0x12d7 --><!-- expect: nm out/funcs_default | grep ' main$' => 12d7 --> The technique has limits: a program not linked with this C runtime (a static one built with another library, a Go or a Rust program, anything with its own `_start`) has a different start-up sequence, and you have to read it.

## 4.11 Annotating by hand: a worked example

Take the `-O1` build of `count_char`. It is optimized, so there is no frame pointer, no stack spill, and the arguments stay in registers. The annotated listing is [`annotated/count_char_O1.txt`](annotated/count_char_O1.txt):

<!-- listing: annotated/count_char_O1.txt:1-19 -->
```text
count_char:
  4011d6: movzx  eax,BYTE PTR [rdi]       ; rdi = a pointer (first argument): load a byte: *s
  4011d9: test   al,al                    ; is that byte zero? (test x,x sets ZF if x == 0)
  4011db: je     401219                   ; yes: the string is empty, go return 0
  4011dd: mov    edx,0x0                  ; edx = 0: the running count, n
  4011e2: nop    DWORD PTR [rax+rax*1+0x0]  ; padding: nothing happens (it aligns the loop)
  4011ea: data16 cs nop WORD PTR [rax+rax*1+0x0]  ; more padding
  4011f5: data16 cs nop WORD PTR [rax+rax*1+0x0]  ; more padding
  401200: cmp    sil,al                   ; sil = low byte of rsi (second argument): c against *s
  401203: sete   al                       ; al = 1 if equal, else 0 (a comparison made a number)
  401206: movzx  eax,al                   ; widen it to 32 bits
  401209: add    edx,eax                  ; n += (*s == c): no branch for the "if"
  40120b: add    rdi,0x1                  ; s++ (a pointer: rdi, 64 bits)
  40120f: movzx  eax,BYTE PTR [rdi]       ; load the next byte
  401212: test   al,al                    ; zero?
  401214: jne    401200                   ; not the terminator: loop
  401216: mov    eax,edx                  ; return n
  401218: ret
  401219: mov    edx,0x0                  ; (the empty-string case) n = 0 ...
```

The steps I follow, and recommend:

1. **List the inputs.** `rdi` is read as a pointer (`BYTE PTR [rdi]`): the first argument is a pointer to bytes. `sil` is read (the low byte of `rsi`): the second argument is a `char`. No other argument register is read.
2. **Find the loop.** The backward jump `jne 401200` is the only backward edge; the loop runs from `401200` to `401214`.
3. **Say what changes in the loop.** `rdi` moves forward by one each pass (`add rdi,0x1`): the pointer walks through the bytes. `edx` accumulates something that comes from a comparison.
4. **Find the exit.** The loop ends when the byte loaded is zero (`test al,al; jne`): the string is **zero-terminated**.
5. **State the result.** `edx` counts the bytes equal to the second argument. It is the number of times a character occurs in a string.

The comparison became arithmetic: `cmp sil,al; sete al; movzx eax,al; add edx,eax` adds 1 when the bytes are equal and 0 when they are not, so there is no branch for the `if`. The source, now:

```c
NOINLINE int count_char(const char *s, char c) {
    int n = 0;
    while (*s) {
        if (*s == c)
            n++;
        s++;
    }
    return n;
}
```

Notice what the machine code gave you and what it did not. It gave you the **algorithm**. It did not give you the names, the `while` (the test is at the bottom and the empty-string case is handled before the loop, which is how the compiler arranges a `while`), or the `if` (a `sete` and an add). Three other things are visible in the listing and mean nothing: the three `nop`-like instructions (`data16 cs nop ...`) are **padding**, so that the loop starts at an address that is a multiple of 16, which the processor fetches faster. A disassembler shows padding; the reader skips it.

## 4.12 What the disassembly cannot tell you

- **Names and comments.** Gone, unless the binary has symbols or debug information.
- **Types, beyond size and signedness.** A 4-byte value is an `int`, an `unsigned`, a `float`, or a `char *` on a 32-bit machine; the instructions that use it (`jl` against `jb`, `cvtsi2ss`, an `addss`) are the evidence.
- **Which source construct was used.** A `for`, a `while` and a `do while` compile to nearly the same loop; a `switch` and an `if` chain compile to a table or a chain depending on the compiler's mood; `x * 10 + 7` is two `lea`s.
- **Inlined functions.** At `-O1` and above a small function may be pasted into its caller, and the call you looked for does not exist (Chapter 7).
- **Where code ends and data begins.** A disassembler will happily decode a jump table as instructions if you point it there. If the output looks like nonsense, ask whether you are looking at data.

## 4.13 Guided exercises

1. **Annotate `classify`.** Without reading `samples/funcs.c`, write the source of `classify` from the `-O0` listing of §4.5, then compare. How many **conditional** and how many **unconditional** jumps are in the function, and where do the unconditional ones go?
2. **`scale` at `-O1`.** State in one line what the two `lea` instructions compute, as a formula in `x`, and say why the compiler did not use `imul`.
3. **A jump table.** Using the table of §4.7, which string does `day_name(3)` return? (Find the address the table gives for case 3, read the instruction there, and look up the string address in `.rodata`.)
4. **A stripped program.** On `out/funcs_o1_stripped`, find `main` with `findmain.py`, then list every `call` inside it (`objdump -d` from that address) and say which are calls to library functions and which are calls to the program's own functions. Match each call to the printed line it produces.
5. **Two syntaxes.** Write the AT&T form of `mov DWORD PTR [rbp-0x8],0x1`, `add DWORD PTR [rbp-0x4],eax` and `cmp eax,DWORD PTR [rbp-0x14]`; check your answers with `objdump -M att`.

## 4.14 Independent challenge

`out/mystery` is a stripped program with four functions chosen by its first argument. Run it (`./out/mystery a 255`, `b 48 18`, `c abc`, `d -250` give outputs: **8, 6, 304891, 100**), but do not read `samples/mystery.c`. For each of the four functions: find it (from the stripped `main`: one `call` per case of the `switch`), read its disassembly, and **write the C source** you think it was. Then test your reading by running the program on at least five inputs per function and computing what your source would print. Write what you were sure of and what you were not.

The solution (what each function does, the source, and the evidence) is in `book_002/exercises/solutions/ch04/`; the check script runs the binary against Python models of the four functions.

## 4.15 Documentation exercise

1. In the Intel manual's `LEA` entry find what happens to the flags, and verify it with a small experiment: a program that sets the carry flag, runs `lea`, and reads the flag. (Book 1 has the assembler; a program of five lines is enough.)
2. Find `ENDBR64` in the manual: what is its encoding, and what does it do on a processor without CET? Check the encoding with `llvm-mc --show-encoding`.
3. In the System V ABI document, find the **red zone** rule (in the section on the stack frame) and the rule for `al` in calls to variadic functions. Which function in `funcs.c` relies on the first, and which instruction in `main` relies on the second?

## 4.16 Summary

- A disassembler gives you facts about instructions; every reading beyond that is an inference. Keep a list of both.
- Intel syntax: destination first. AT&T: source first, `%` registers, `$` constants, `offset(base)` memory operands, a size suffix.
- **A function's first instructions tell you its arguments** (`rdi`, `rsi`, `rdx`, `rcx`, `r8`, `r9`; the result in `rax`); `push rbp; mov rbp,rsp` and `pop rbp; ret` is the frame pointer pattern of unoptimized code; a leaf function may use the red zone below `rsp`.
- A decision is `cmp`/`test` plus a jump that **skips** the `if`'s body, so the condition is inverted; `jl/jg` are signed, `jb/ja` unsigned. Optimizers use `cmov` and `setcc` to avoid branches.
- Loops are backward jumps, often with the test at the bottom. `lea` is arithmetic whenever its operand is not an address anyone will read. A **jump table** is a `switch`.
- `call X@plt` is a call to the library function X, through the PLT and a GOT slot the loader fills in. `_start` calls `__libc_start_main(main, ...)`: `main` is in `rdi`.
- Padding, `endbr64` and `rip`-relative addressing are noise to learn to skip.

## 4.17 What to carry forward

Chapter 5 teaches you to read the C that Ghidra's decompiler prints, one construct at a time and always next to the instructions it comes from. Chapter 6 gives you Ghidra, which does for you what this chapter did by hand: finds the functions, names the variables, and shows C-like code for them. You will be able to **check** what it says, because you can read the instructions underneath. Chapter 7 shows what a compiler does at `-O2` and `-O3`, with inlining and loop transformations, so that the code stops looking like the source at all.

*Checked:* every listing and output in this chapter is pinned to the programs in this directory by `make prose`; `make test` also checks that each annotated listing matches the real disassembly, that the helper scripts agree with `nm`, and the solutions. The pinned output was produced on Ubuntu 26.04 with GCC 15.2.0, binutils 2.46 and LLVM 21.1.8: another compiler version changes addresses and sometimes instructions, and that is why the compiler and its options are stated everywhere above. **Not tested:** a Windows or a macOS compiler, and anything compiled by Clang (Chapter 7 compares the two compilers).
