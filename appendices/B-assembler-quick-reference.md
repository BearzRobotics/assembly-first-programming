# Appendix B — Instructions and Directives (llvm-mc): a Quick Reference

A cheat sheet for the instructions and assembler directives used in this book, plus the other common ones you will meet. It is a *reminder*, not a replacement for the manuals. Registers, flags, and jump conditions are in Appendix C; system calls are in Appendix D.

> **Look it up.** The authority on every instruction is the [Intel SDM](https://cdrdv2.intel.com/v1/dl/getContent/671200), Volume 2: each instruction has an entry titled like *DIV—Unsigned Divide*, with *Operation* and *Flags Affected*. For the assembler: the [llvm-mc command guide](https://llvm.org/docs/CommandGuide/llvm-mc.html) for the tool, and the GNU assembler manual for the directives it shares with `llvm-mc`: [Pseudo-Ops](https://sourceware.org/binutils/docs/as/Pseudo-Ops.html) (the list of directives), [i386-Syntax](https://sourceware.org/binutils/docs/as/i386_002dSyntax.html) (Intel syntax and memory operands), [Macro](https://sourceware.org/binutils/docs/as/Macro.html), [Symbol Names](https://sourceware.org/binutils/docs/as/Symbol-Names.html). `llvm-mc` implements most, not all, of the GNU directives; when in doubt, assemble a one-line test.

**How it was checked.** I wrote a program with an example of every instruction in the tables below that I list as "tested", ran it, and compared each result with the value computed independently in Python: 42 examples, no mismatches. The directive bytes were checked by dumping what the assembler emitted. The flag behavior in §B.7 was checked by reading the flags register in a debugger after each instruction.

## B.1 Reading an instruction

```gas
label:  mnemonic  destination, source      # comment
```

- **Destination first** (Intel syntax): `mov rax, rbx` copies `rbx` **into** `rax`.
- Operands are **registers** (`rax`), **immediates** (numbers: `5`, `0x10`, `'A'`), or **memory** in brackets (`[rbx+8]`, or `[rip+name]` for a variable). At most **one** memory operand. Both operands must be the same size, unless the instruction converts (`movzx`, `movsx`).
- A memory operand needs a size keyword (`byte ptr`, `word ptr`, `dword ptr`, `qword ptr`) when no register shows the size: `mov dword ptr [rip+x], 1`. A bare name is *memory*, so a name used as a number needs `offset`: `mov rsi, offset msg`. (Appendix C §C.7.)
- Numbers: decimal `255`; hexadecimal `0xFF`; binary `0b11111111`; octal with a leading zero, `0377`; a character `'A'` (= 65); and expressions such as `0x10+5`. All of these were assembled and the values checked.

## B.2 Moving data

| Instruction | Does | Example → result (tested) |
|---|---|---|
| `mov d, s` | copy `s` to `d` | `mov rax, 5` → `rax = 5` |
| `movzx d, s` | copy a smaller `s`, **zero-extending** | byte `0xF0` → `eax = 0xF0` |
| `movsx d, s` | copy a smaller `s`, **sign-extending** | byte `0xF0` → `eax = 0xFFFFFFF0` |
| `movsxd rd, s32` | sign-extend 32 → 64 | `0xFFFFFFFE` → `rax = -2` |
| `lea d, [addr]` | store the **address** computed (no memory read, no flags) | `lea rax,[rbx+rcx*4+3]` with `rbx=10, rcx=2` → `21` |
| `xchg a, b` | swap | `rax=1, rbx=2` → `rax = 2` |
| `push s` / `pop d` | stack: `rsp-=8; [rsp]=s` / `d=[rsp]; rsp+=8` | `push rax ... pop rax` restores `rax` |
| `bswap r` | reverse the byte order of a register | `0x11223344` → `0x44332211` |
| `cdq` / `cqo` | sign-extend `eax` into `edx:eax` / `rax` into `rdx:rax` (before `idiv`) | `eax=-5` → `edx=0xFFFFFFFF` |

`mov` between two memory locations does not exist: go through a register.

## B.3 Arithmetic

| Instruction | Does | Example → result (tested) |
|---|---|---|
| `add d, s` | `d = d + s` | `40 + 2` → `42` |
| `sub d, s` | `d = d - s` | `40 - 50` → `-10` |
| `inc d` / `dec d` | `d ± 1` (**does not change `CF`**) | `5` → `inc, inc, dec` → `6` |
| `neg d` | `d = -d` | `5` → `-5` |
| `adc d, s` / `sbb d, s` | add / subtract **with the carry flag**: multi-register arithmetic | `0xFFFF...FFFF + 1` then `adc rdx,0` → `rdx = 1` |
| `imul d, s` | signed multiply, low half of the result | `6 × 7` → `42` |
| `imul d, s, imm` | `d = s × imm` | `7 × 10` → `70` |
| `mul s` | **unsigned** `rdx:rax = rax × s` (the 64-bit form) | `0x8000000000000000 × 4` → `rdx = 2, rax = 0` |
| `div s` | **unsigned** divide `edx:eax` by `s`: quotient → `eax`, remainder → `edx` | `100 ÷ 7` → `14` rem `2` (zero `edx` first!) |
| `idiv s` | **signed** divide: use `cdq` first | `-100 ÷ 7` → `-14` rem `-2` |

`div` and `idiv` fault (SIGFPE) if the divisor is 0 *or* the quotient does not fit (Chapter 4's broken program).

## B.4 Logic and bit operations

| Instruction | Does | Example → result (tested) |
|---|---|---|
| `and d, s` | bitwise AND: keep selected bits (**mask**) | `0xCC & 0x0F` → `0x0C` |
| `or d, s` | bitwise OR: **set** bits | `0xCC \| 0x0F` → `0xCF` |
| `xor d, s` | bitwise exclusive-OR: **flip** bits | `0xCC ^ 0xFF` → `0x33` |
| `xor eax, eax` | the idiom to **zero** a register | → `rax = 0` |
| `not d` | flip every bit | `0x0F` → `0xFFFFFFF0` (32-bit) |
| `shl d, n` | shift left (×2 per step); `n` is a number or `cl` | `1 << 3` → `8`; `3 << cl(4)` → `48` |
| `shr d, n` | shift right, filling with 0 (unsigned ÷2) | `0x80000000 >> 1` → `0x40000000` |
| `sar d, n` | shift right, **keeping the sign** (signed ÷2) | `0x80000000 >> 1` → `0xC0000000` |
| `rol d, n` / `ror d, n` | rotate left / right: bits leaving one end re-enter at the other | `0x81` rol 1 → `0x03`; ror 1 → `0xC0` (byte, tested) |
| `rcl d, n` / `rcr d, n` | rotate **through the carry flag** (`CF` is a 9th bit) | `CF=1`, `0x40` rcl 1 → `0x81` (byte, tested) |
| `stc` / `clc` / `cmc` | set / clear / complement `CF` | `stc` → `CF = 1` |
| `bt d, n` | copy bit `n` of `d` into `CF` | `bt 0b100, 2` → `CF = 1` |
| `bts d, n` / `btr d, n` / `btc d, n` | test bit `n` into `CF`, then set / reset / flip it | `bts 0, 5` → `32`; `btr 32, 5` → `0` (tested) |
| `popcnt d, s` | count the 1 bits of `s` | `popcnt 0xF0F0` → `8` (tested) |
| `bsf d, s` / `bsr d, s` | index of the lowest / highest 1 bit of `s`; if `s` is 0, `ZF = 1` and `d` is **left unchanged** (check `ZF`) | `bsf 0x28` → `3`; `bsr 0x28` → `5` (tested) |
| `tzcnt d, s` | like `bsf`, but for 0 it gives the operand size (and sets `CF`) | `tzcnt 0x28` → `3`; `tzcnt` of 0 (32-bit) → `32` (tested) |
| `andn d, a, b` | `d = (not a) and b` in one instruction (BMI1) | `andn 0b1100, 0b1010` → `2` (tested) |
| `test a, b` | like `and`, **result discarded**, flags kept | `test eax, 1` → `ZF=1` if the low bit is 0 |

## B.5 Comparing, branching, and calling

| Instruction | Does |
|---|---|
| `cmp a, b` | compute `a - b`, **keep only the flags** (then branch) |
| `jmp label` | always jump |
| `jcc label` | jump if a condition holds: `je`, `jne`, `ja`, `jb`, `jl`, `jg`, ... (all the conditions are in Appendix C §C.4) |
| `set<cc> byte` | store 1 if the condition holds, else 0 (tested: `cmp -1, 1` then `setl` → 1, `seta` → 1) |
| `cmov<cc> d, s` | `d = s` only if the condition holds (tested: a minimum with `cmovl`) |
| `call f` | push the return address, jump to `f` |
| `ret` | pop the return address into `rip` |
| `leave` | `mov rsp, rbp ; pop rbp` |
| `syscall` | ask the kernel (Appendix D) |
| `nop` | do nothing |
| `loop L` | `rcx -= 1`, then jump to `L` if `rcx` is not 0 (no flags). Slower than `dec`/`jnz` on modern CPUs, so the book uses `dec`/`jnz`; you will meet `loop` in older code | counts three passes (tested) |
| `jrcxz L` | jump to `L` if `rcx` is 0, without touching flags (`jecxz` for `ecx`) | skips a `rep` string instruction when the count is 0 (tested) |
| `xlatb` | `al = [rbx + al]`: a one-byte table lookup | `rbx` = a 16-character digit table, `al = 11` → `'b'` (tested) |

The two idioms for a loop:

```gas
        mov   ecx, 5
.L_again: ...                    # the body
        dec   ecx
        jnz   .L_again          # repeat until ecx reaches 0     (tested: sums 5+4+3+2+1 = 15)
```

```gas
        xor   ecx, ecx
.L_again: ...
        inc   ecx
        cmp   ecx, 6
        jb    .Lsum_bytes_again # repeat while ecx < 6 (unsigned)
```

## B.6 String and block instructions

With the **direction flag clear** (the normal state), they walk forward. `rep` repeats `rcx` times.

| Instruction | Does | Example (tested) |
|---|---|---|
| `rep movsb` | copy `rcx` bytes from `[rsi]` to `[rdi]` | copy a 4-byte value: `0x44332211` |
| `rep stosb` | store `al` into `rcx` bytes at `[rdi]` | `al = 0x41`, 4 bytes → `0x41414141` |
| `repne scasb` | scan forward from `[rdi]` until a byte equals `al` (or `rcx` runs out) | search for `'w'` in `Hello, world` → index 7 (Chapter 8) |
| `repe cmpsb` | compare `[rsi]` with `[rdi]` while equal; `ZF` = 1 if all `rcx` matched | `Hello, world` against `Hello, World` → stops, `ZF = 0` |
| `lodsb` | `al = [rsi]`, `rsi` moves on | |
| `cld` / `std` | direction flag forward (normal) / backward (overlapping copies; restore with `cld`) | backward copy of `abcd` two places right → `ababcd` |

(`movsw`, `movsd`, `movsq` and `stosw`, `stosd`, `stosq` move 2, 4, or 8 bytes at a time.) Intel SDM entries: *MOVS/MOVSB/MOVSW/MOVSD/MOVSQ* and *REP*.

## B.7 Which instructions change the flags

Tested by making `CF` equal 1 first, then running the instruction and reading the flags in GDB.

| Changes the flags | Leaves the flags alone |
|---|---|
| `add`, `sub`, `adc`, `sbb`, `cmp`, `neg` | `mov`, `movzx`, `movsx`, `movsxd` |
| `and`, `or`, `xor`, `test` (these **clear** `CF` and `OF`) | `lea` |
| `shl`, `shr`, `sar` (`CF` = the last bit shifted out) | `push`, `pop` |
| `inc`, `dec` (change all status flags **except `CF`**) | `set<cc>`, `cmov<cc>` |
| `mul`, `imul`, `div`, `idiv` (see the SDM entries for which) | `jmp`, `jcc`, `call`, `ret` |

**Instructions you will see in old books but cannot use.** The decimal-adjust family (`aaa`, `aas`, `aam`, `aad`, `daa`, `das`) and the 16-bit `bound`, `into`, and `pusha`/`popa` exist only in 32-bit and 16-bit code. In 64-bit mode `llvm-mc` rejects every one of them (tested); for example `aaa` gives `instruction requires: Not 64-bit mode`, and `pusha` gives `invalid instruction mnemonic 'pusha'`. Turning a number into digits is done with division (Chapter 8) or, for hex, shifts (Chapter 10).

Specifics seen in the tests: `neg` sets `CF` only when the operand was non-zero; `inc` and `dec` kept `CF = 1` from an earlier `add`. **Never put a flag-changing instruction between a `cmp` and the jump that uses it** (Chapter 5's broken program).

## B.8 Directives

A **directive** tells the assembler something; it is not an instruction the CPU runs. Directives start with a dot. I assembled every form below and dumped the bytes to confirm them.

### Layout and symbols

| Directive | Meaning |
|---|---|
| `.intel_syntax noprefix` | read Intel syntax with plain register names (put this first in every file); `.att_syntax` switches back |
| `.text` | code |
| `.data` | initialized, writable data |
| `.section .rodata` | initialized, read-only data |
| `.bss` | zero-filled space; costs no file size |
| `.globl label` | export a symbol: `_start` must be global |
| `.extern label` | a symbol defined in another file or library (Chapters 24 and 25); `llvm-mc` also treats any undefined name as external |
| `.balign N` | pad up to a multiple of `N` bytes |
| `.code16` / `.code32` / `.code64` | assemble 16-, 32-, or 64-bit instructions (the target default is 64 for `x86_64`) |

### Data

| Directive | Meaning | Example → bytes emitted |
|---|---|---|
| `.byte`, `.word`, `.long`, `.quad` | define 1, 2, 4, 8-byte values (little-endian) | `.byte 1, 2, 3` → `01 02 03`; `.word 0x1234` → `34 12`; `.long 0xAABBCCDD` → `dd cc bb aa` |
| `.ascii "text"` | the bytes of the text, nothing added; C-style escapes `\n`, `\t`, `\0` | `.ascii "Hi\n"` → `48 69 0a`; `.byte 10, 0` → `0a 00` |
| `.asciz "text"` / `.string "text"` | the text plus a terminating zero byte | `.asciz "Hi\n"` → `48 69 0a 00` |
| `.fill N, size, value` | repeat `N` units of `size` bytes | `.fill 3, 1, 0xEE` → `ee ee ee` |
| `.skip N` | reserve `N` zero bytes (in `.bss`, costs no file space) | `buf: .skip 4` |
| `.equ name, expr` | define a constant (no storage); `.set` is the same | `.equ len, . - a` (here 30) |
| `.` | the current position (NASM's `$`) | `. - label` is a length |

### Macros, conditionals, files

| Directive | Meaning |
|---|---|
| `.macro name p1, p2` ... `.endm` | a multi-line text macro; use a parameter as `\p1`; `\@` is a number that is different for each use (for unique labels: `.Lloop\@:`); `p2:vararg` makes the last parameter take the rest of the line; `\()` separates a parameter from following text (`\name\()_len`) |
| `.include "file"` | paste another file (search path with `llvm-mc -I dir/`) |
| `.if expr` / `.else` / `.endif`, `.ifdef`, `.ifndef` | conditional assembly; define a name from the command line with `--defsym NAME=value` |
| `.equ` chains | name the offsets of a record: `.equ rec.a, 0` then `.equ rec.b, rec.a + 4`, and `.equ rec_size, rec.b + 2` (`llvm-mc` has no `struc`) |

(Chapters 6, 10, and 12.)

## B.9 Intel and AT&T notation

This book writes **Intel** syntax. You will meet **AT&T** syntax in disassembler output (GDB, LLDB, and `objdump` print it by default; `llvm-objdump` too), in older documentation, and in the GNU assembler. `llvm-mc` also reads AT&T syntax by default, which is why every file here starts with `.intel_syntax noprefix`. Both describe the *same machine code*; only the notation differs. The pairs below are real: I assembled each line and let `objdump` print it both ways.

| Intel (this book) | AT&T |
|---|---|
| `mov rax, rbx` | `mov %rbx,%rax` |
| `mov eax, 5` | `mov $0x5,%eax` |
| `mov rax, [rbx]` | `mov (%rbx),%rax` |
| `mov rax, [rbx+8]` | `mov 0x8(%rbx),%rax` |
| `mov eax, [rbx+rcx*4]` | `mov (%rbx,%rcx,4),%eax` |
| `mov eax, [rbx+rcx*4+8]` | `mov 0x8(%rbx,%rcx,4),%eax` |
| `mov byte ptr [rbx], 7` | `movb $0x7,(%rbx)` |
| `mov dword ptr [rbx], 7` | `movl $0x7,(%rbx)` |
| `movzx eax, byte ptr [rbx]` | `movzbl (%rbx),%eax` |
| `movsxd rax, dword ptr [rbx]` | `movslq (%rbx),%rax` |
| `lea rax, [rbx+rcx*2+5]` | `lea 0x5(%rbx,%rcx,2),%rax` |
| `sub rsp, 16` | `sub $0x10,%rsp` |
| `cmp eax, 10` | `cmp $0xa,%eax` |
| `push rbp` | `push %rbp` |

The differences, in one list:

1. **Operand order is reversed**: AT&T is *source first*, destination last.
2. **Registers** carry a `%` prefix; **immediates** a `$`.
3. **Memory** is `displacement(base,index,scale)` instead of `[base+index*scale+displacement]`.
4. **Size** is part of the mnemonic (`movb`, `movw`, `movl`, `movq`; `movzbl` = "move, zero-extend, byte to long") instead of a `byte`/`dword` keyword on the operand.
5. Numbers are shown in hex with `0x`, as in Intel output from `objdump`.

Switching the display (the choice of syntax does not change the program):

| Tool | Show Intel syntax |
|---|---|
| GDB | `set disassembly-flavor intel` |
| LLDB | `settings set target.x86-disassembly-flavor intel` |
| `objdump` | `objdump -d -M intel file` |
| GCC and Clang (compiler output) | `-masm=intel` (for example `gcc -S -O2 -masm=intel file.c`) |

## B.10 Converting from NASM

Most assembly tutorials use **NASM**. Its instructions are the same as ours; the *assembler syntax around them* differs. Each row below was converted by a script and then checked: every program in this book was translated from NASM and produces identical output.

| NASM | `llvm-mc` (this book) |
|---|---|
| `; comment` | `# comment` (a `;` *separates statements*) |
| `default rel` (then `[x]`) | write `[rip + x]` |
| `section .data` / `.text` / `.bss` | `.data` / `.text` / `.bss` |
| `global _start` / `extern f` | `.globl _start` / `.extern f` |
| `msg: db "Hi", 10` | `msg: .ascii "Hi\n"` |
| `db "Hi", 0` | `.asciz "Hi"` |
| `dw`, `dd`, `dq` | `.word`, `.long`, `.quad` |
| `buf: resb 16`, `resd 4` | `buf: .skip 16`, `.skip 16` |
| `times 8 db 0` | `.fill 8, 1, 0` |
| `len: equ $ - msg` | `.equ len, . - msg` |
| `mov rsi, msg` | `mov rsi, offset msg` |
| `mov rdx, len` | `mov rdx, offset len` |
| `mov al, [msg]` (with `default rel`) | `mov al, [rip + msg]` |
| `mov byte [x], 1` | `mov byte ptr [rip + x], 1` |
| `0FFh`, `1010b`, `0o755` | `0xFF`, `0b1010`, `0755` |
| `%include "f.inc"` | `.include "f.inc"` |
| `%define N 5` | `.equ N, 5` |
| `%ifndef N` ... `%endif` | `.ifndef N` ... `.endif` |
| `%macro m 2` ... `%1` `%%lbl` ... `%endmacro` | `.macro m a, b` ... `\a` `.Llbl\@` ... `.endm` |
| `.loop:` (local to the previous label) | `.Lfunction_loop:` (a `.L` label is private to the file; include the function's name so two functions can both have a "loop") |
| `align 8` | `.balign 8` |
| `struc point` ... `endstruc` | a chain of `.equ` lines (§B.8) |
| `bits 16` | `.code16` |
| `nasm -f elf64 -g -F dwarf x.asm` | `llvm-mc -filetype=obj -triple=x86_64-linux-gnu -g x.asm -o x.o` |
| `nasm -DN=5` | `llvm-mc --defsym N=5` |

**Two traps that NASM does not have.**

1. *A bare name is memory.* `mov rdx, length` loads from the address `length`. Always write `mov rdx, offset length` (or `mov edx, offset length`). With a constant made by `. - label` the wrong form assembles without any error and crashes at run time: I tested `mov rdx, length` and the program died with a segmentation fault.
2. *`offset` takes a name plus or minus a number only.* `offset N * 2` is an error. For a constant made of plain numbers you may write `mov ecx, N * 2` (the bare form is fine for pure numbers); otherwise compute it into a register.

## B.11 Comparing the assemblers

| | NASM | `llvm-mc` | GNU `as` |
|---|---|---|---|
| Part of | stand-alone project | LLVM | GNU Binutils (the assembler behind GCC) |
| Syntax on x86 | its own Intel-style syntax | AT&T by default; Intel with `.intel_syntax noprefix` | AT&T by default; Intel with `.intel_syntax noprefix` |
| Directives | its own (`db`, `equ`, `%macro`) | GNU `as` directives (`.byte`, `.equ`, `.macro`) | GNU `as` directives |
| Targets | x86 only (16, 32, 64-bit) | every backend the LLVM build includes: `-triple=` picks x86, ARM, RISC-V, AVR, ... | one target per `as` build |
| Other tools | needs a linker | pairs with `llvm-objdump`, `llvm-objcopy`, and `clang` | pairs with `ld`, `objdump`, GCC |
| Macros | the most powerful of the three | GNU-style, good enough | GNU-style |
| Tutorials | by far the most | fewer | many (mostly AT&T) |

**Why this book uses `llvm-mc`.** An LLVM built with all of its backends is *one* installation that can assemble, disassemble, and convert object files for many processors, and Part V of this book visits several. GNU `as` and GCC are built *per target*: to work on ARM or AVR you install (or build) another assembler and another compiler, and then maintain several tool chains. NASM is excellent for x86, and is what most tutorials teach, but it does not help with the other machines. We still use the GNU linker `ld`, which links `llvm-mc` object files without complaint.

**16-bit real mode.** The firmware chapter (Part V) needs 16-bit code. I confirmed that this works with `llvm-mc`: write `.code16`, assemble with `-triple=i686-none-elf`, and link with `ld -m elf_i386 -Ttext=0x7c00 --oformat binary boot.o -o boot.bin`; a 512-byte boot sector with the `0x55 0xAA` signature at the end (`.org 510` then `.word 0xaa55`) came out byte-correct. `llvm-objcopy -O binary boot.o boot.bin` also produces the flat file.
