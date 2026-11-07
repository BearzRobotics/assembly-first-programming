# Appendix B — NASM Instructions and Directives: a Quick Reference

A cheat sheet for the instructions and assembler directives used in this book, plus the other common ones you will meet. It is a *reminder*, not a replacement for the manuals. Registers, flags, and jump conditions are in Appendix C; system calls are in Appendix D.

> **Look it up.** The authority on every instruction is the [Intel SDM](https://cdrdv2.intel.com/v1/dl/getContent/671200), Volume 2: each instruction has an entry titled like *DIV—Unsigned Divide*, with *Operation* and *Flags Affected*. For the assembler: the [NASM manual](https://www.nasm.us/doc/): [§3.1 source line layout](https://www.nasm.us/doc/nasm03.html#section-3.1), [§3.2 pseudo-instructions (`db`, `resb`, `equ`, `times`)](https://www.nasm.us/doc/nasm03.html#section-3.2), [§3.3 effective addresses](https://www.nasm.us/doc/nasm03.html#section-3.3), [§5.6 macros](https://www.nasm.us/doc/nasm05.html#section-5.6), [§6.14 `struc`](https://www.nasm.us/doc/nasm06.html#section-6.14), [§8 directives](https://www.nasm.us/doc/nasm08.html).

**How it was checked.** I wrote a program with an example of every instruction in the tables below that I list as "tested", ran it, and compared each result with the value computed independently in Python: 42 examples, no mismatches. The directive bytes were checked by dumping what the assembler emitted. The flag behavior in §B.8 was checked by reading the flags register in GDB after each instruction.

## B.1 Reading an instruction

```gas
label:  mnemonic  offset destination, offset source # comment
```

- **Destination first** (Intel syntax): `mov rax, rbx` copies `rbx` **into** `rax`.
- Operands are **registers** (`rax`), **immediates** (numbers: `5`, `0x10`, `'A'`), or **memory** in brackets (`[rbx+8]`). At most **one** memory operand. Both operands must be the same size, unless the instruction converts (`movzx`, `movsx`).
- A memory operand needs a size keyword (`byte`, `word`, `dword`, `qword`) when no register shows the size: `mov dword [x], 1`. (Appendix C §C.7.)
- Numbers: decimal `255`; hexadecimal `0xFF` or `0FFh`; binary `0b11111111` or `11111111b`; octal `0o377` or `377o`; a character `'A'` (= 65); and expressions such as `0x10+5`. All of these were assembled and the values checked.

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
| `bt d, n` | copy bit `n` of `d` into `CF` | `bt 0b100, 2` → `CF = 1` |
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

The two idioms for a loop:

```gas
        mov   ecx, 5
# MANUAL: .again: ...
.again: ...                      # the body
        dec   ecx
        jnz   .L_again          # repeat until ecx reaches 0     (tested: sums 5+4+3+2+1 = 15)
```

```gas
        xor   ecx, ecx
# MANUAL: .again: ...
.again: ...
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

Specifics seen in the tests: `neg` sets `CF` only when the operand was non-zero; `inc` and `dec` kept `CF = 1` from an earlier `add`. **Never put a flag-changing instruction between a `cmp` and the jump that uses it** (Chapter 5's broken program).

## B.8 Directives

A **directive** tells the assembler something; it is not an instruction the CPU runs. I assembled every form below and dumped the bytes to confirm them.

### Layout and symbols

| Directive | Meaning |
|---|---|
| `bits 64` | assemble 64-bit code (with `-f elf64` this is the default) |
| `default rel` | use RIP-relative addressing for `[label]` operands (put this first in every file; Chapter 3) |
| `section .text` | code |
| `section .data` | initialized, writable data |
| `section .rodata` | initialized, read-only data |
| `section .bss` | zero-filled space; costs no file size |
| `global label` | export a symbol: `_start` must be global |
| `extern label` | a symbol defined in another file or library (Chapters 19 and 20) |
| `align N` / `alignb N` | pad (code/data) / reserve (`.bss`, `struc`) up to a multiple of `N` |

### Data

| Directive | Meaning | Example → bytes emitted |
|---|---|---|
| `db`, `dw`, `dd`, `dq` | define 1, 2, 4, 8-byte values (little-endian) | `db 1, 2, 3` → `01 02 03`; `dw 0x1234` → `34 12`; `dd 0xAABBCCDD` → `dd cc bb aa` |
| strings | text in quotes | `db "Hi", 10, 0` → `48 69 0a 00` |
| backtick strings | with C-style escapes (`\n`, `\t`, ...) | ``db `A\tB\n` `` → `41 09 42 0a` |
| `times N db x` | repeat | `times 3 db 0xEE` → `ee ee ee` |
| `resb`, `resw`, `resd`, `resq` | reserve `N` zeroed units in `.bss` | `buf: resb 4` |
| `equ` | define a constant (no storage) | `len: equ $ - a` (here 30) |
| `$` / `$$` | the current position / the start of the section | `$ - label` is a length |
| `%define NAME 18` | text constant | `db LIMIT` → `12` |
| `%assign N 3` | numeric constant that can be redefined | |

### Macros, files, records

| Directive | Meaning |
|---|---|
| `%macro name N` ... `%endmacro` | a multi-line text macro with `N` parameters (`%1`, `%2`); `%%label` makes labels unique per use; `2+` as the count makes the last parameter take the rest of the line |
| `%include "file"` | paste another file (search path with `nasm -I dir/`) |
| `struc name` ... `endstruc` | name the offsets of a record; defines `name_size` |
| `istruc name` / `at field, ...` / `iend` | an instance of a record |

(Chapters 6, 10, and 12.)

## B.9 Intel and AT&T notation

This book writes **Intel** syntax. You will meet **AT&T** syntax in disassembler output (GDB and `objdump` print it by default), in older documentation, and in the GNU assembler. Both describe the *same machine code*; only the notation differs. The pairs below are real: I assembled each line and let `objdump` print it both ways.

| Intel (this book) | AT&T |
|---|---|
| `mov rax, rbx` | `mov %rbx,%rax` |
| `mov eax, 5` | `mov $0x5,%eax` |
| `mov rax, [rbx]` | `mov (%rbx),%rax` |
| `mov rax, [rbx+8]` | `mov 0x8(%rbx),%rax` |
| `mov eax, [rbx+rcx*4]` | `mov (%rbx,%rcx,4),%eax` |
| `mov eax, [rbx+rcx*4+8]` | `mov 0x8(%rbx,%rcx,4),%eax` |
| `mov byte [rbx], 7` | `movb $0x7,(%rbx)` |
| `mov dword [rbx], 7` | `movl $0x7,(%rbx)` |
| `movzx eax, byte [rbx]` | `movzbl (%rbx),%eax` |
| `movsxd rax, dword [rbx]` | `movslq (%rbx),%rax` |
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
