# Appendix C — x86-64 Instruction Reference

A compact reference for reading disassembly (Intel syntax, destination first), not a replacement for the manual. Where a block of output appears, it was produced by the tool named in the test and is re-checked by `make test` in this directory (`llvm-mc` from LLVM 21.1.8 for encodings, `gcc` 15.2.0 for code). Everything else is from the **Intel® 64 and IA-32 Architectures Software Developer's Manual (SDM)**, volumes 1 and 2, cached in this repository as [intel-sdm.pdf](../../reference/manuals/vendor/intel-sdm.pdf) and marked **(SDM)** below: *from the documentation, not re-run*. Book 1 teaches the instructions one at a time: [Book 1, Chapters 4 and 5](../../book_001/chapters/04-registers-memory-instructions/README.md) (registers, memory, flags); this book's [Chapter 4](../chapters/04-reading-disassembly/README.md) teaches reading them.

## C.1 Registers and their names

```text
 64-bit  32-bit  16-bit  8-bit (low)   8-bit (high)
 rax     eax     ax      al            ah
 rbx     ebx     bx      bl            bh
 rcx     ecx     cx      cl            ch
 rdx     edx     dx      dl            dh
 rsi     esi     si      sil
 rdi     edi     di      dil
 rbp     ebp     bp      bpl
 rsp     esp     sp      spl
 r8-r15  r8d-r15d r8w-r15w r8b-r15b
 rip     (instruction pointer, read only through call/lea [rip+x])
```

**The rule that surprises everyone (SDM, vol. 1, §3.4.1.1):** a write to a 32-bit register sets the upper 32 bits of the 64-bit register to zero; a write to a 16-bit or 8-bit register does not touch the other bits. Tested: the program `samples/zext.s` loads `-1` into `rax`, writes `1` to `eax`, shifts `rax` right by 32 and exits with what is left. The exit status:

<!-- run: samples/out/zext; echo "exit status $?" -->
```text
exit status 0
```

Zero means the upper half was cleared. This is why compilers write `xor eax, eax` (two bytes) instead of `xor rax, rax` (three), and why `mov eax, edi` appears where a 64-bit zero-extension is wanted.

## C.2 Flags and condition codes

The flags a program branches on: **ZF** zero, **SF** sign, **CF** carry (unsigned overflow/borrow), **OF** overflow (signed), **PF** parity of the low byte. `cmp a, b` sets them as `a - b` would, without storing; `test a, b` sets them as `a & b`. Each `jcc`, `setcc` and `cmovcc` has the same sixteen conditions; the table lists the `cmovcc` second opcode byte (the first is `0f`) as assembled by `llvm-mc` and the flags tested **(SDM, vol. 1, appendix B)**:

<!-- run: samples/cc.sh -->
```text
o    0x40  OF=1
no   0x41  OF=0
b    0x42  CF=1
ae   0x43  CF=0
e    0x44  ZF=1
ne   0x45  ZF=0
be   0x46  CF=1 or ZF=1
a    0x47  CF=0 and ZF=0
s    0x48  SF=1
ns   0x49  SF=0
p    0x4a  PF=1
np   0x4b  PF=0
l    0x4c  SF!=OF
ge   0x4d  SF=OF
le   0x4e  ZF=1 or SF!=OF
g    0x4f  ZF=0 and SF=OF
```

Synonyms the disassembler may choose between: `e`/`z`, `ne`/`nz`, `b`/`c`/`nae`, `ae`/`nc`/`nb`, `a`/`nbe`, `l`/`nge`, `ge`/`nl`, `le`/`ng`, `g`/`nle`. Unsigned comparisons use **b, be, a, ae**; signed comparisons use **l, le, g, ge**. Seeing `ja`/`jb` tells you the source compared unsigned values; seeing `jg`/`jl` tells you it compared signed ones.

## C.3 The instructions you meet most

| Instruction | Effect | Flags | Notes (all **SDM**) |
|---|---|---|---|
| `mov d, s` | copy | none | no memory-to-memory form; `mov r32, imm32` zero-extends |
| `movzx d, s` / `movsx d, s` | widen, zero or sign | none | `movsxd r64, r/m32` is the 32 to 64-bit sign extension (`cdqe` does it in `rax`) |
| `lea d, [addr]` | compute the address, do not read memory | none | used for arithmetic: `lea eax, [rdi+rdi*4]` is `x * 5` |
| `add`, `sub`, `and`, `or`, `xor` | arithmetic and logic | ZF SF CF OF PF | `xor r, r` clears and breaks dependency |
| `inc`, `dec` | +1 / -1 | all but CF | |
| `neg`, `not` | two's complement / bitwise not | `neg` all, `not` none | |
| `imul d, s` / `imul d, s, imm` | signed multiply, low half | CF OF | the one-operand form uses `rdx:rax` |
| `mul`, `div` / `idiv` | `rdx:rax` by operand | undefined for `div` | divide-by-zero or overflow raises `#DE` (a crash) |
| `cdq`, `cqo` | sign-extend `eax` to `edx:eax`, `rax` to `rdx:rax` | none | the setup for `idiv` |
| `shl`, `shr`, `sar`, `rol`, `ror` | shifts and rotates | CF OF ZF SF | count in `cl` or an immediate; `shr` zero-fills, `sar` copies the sign |
| `cmp`, `test` | compare, no store | all | followed by `jcc`, `setcc` or `cmovcc` |
| `jmp`, `jcc`, `call`, `ret` | control transfer | none | `call` pushes the return address; `jmp [mem]` and `call reg` are indirect |
| `push`, `pop` | stack | none | `push` subtracts 8 from `rsp` and stores |
| `leave` | `mov rsp, rbp; pop rbp` | none | frame teardown |
| `setcc r8`, `cmovcc` | conditional byte / move | none | branch-free code |
| `rep movsb`, `rep stosb` | copy or fill `rcx` bytes | none | `rsi`, `rdi`, `rcx`; compilers emit them for `memcpy`/`memset` of unknown size |
| `syscall` | enter the Linux kernel | clobbers `rcx`, `r11` | [Appendix D](D-system-v-amd64-calling-convention.md) lists the registers |
| `nop`, `endbr64`, `int3`, `ud2` | padding / CET marker / breakpoint / invalid instruction | none | see C.5 |
| `cpuid`, `rdtsc`, `xgetbv` | CPU queries | | appear in anti-analysis code and runtime dispatch |

## C.4 Encodings, checked

The bytes below are what `llvm-mc` (LLVM 21.1.8) produces for each line of `samples/insns.s`. Read them with the three rules of the format **(SDM, vol. 2, chapter 2)**: an optional **REX** prefix `0100WRXB` (`48` = 64-bit operand; `W`=1) comes first; then the opcode (one byte, or `0f` plus one, or `0f 38`/`0f 3a` plus one); then a **ModRM** byte `mod(2) reg(3) rm(3)`, an optional **SIB** byte `scale(2) index(3) base(3)`, a displacement and an immediate.

<!-- run: samples/encodings.sh samples/insns.s -->
```text
mov rax, rbx                             48 89 d8
mov eax, 1                               b8 01 00 00 00
mov rax, qword ptr [rbx + 8*rcx + 16]    48 8b 44 cb 10
movzx eax, byte ptr [rdi]                0f b6 07
movsxd rax, edi                          48 63 c7
lea rax, [rdi + 4*rdi]                   48 8d 04 bf
add rax, 8                               48 83 c0 08
sub rsp, 24                              48 83 ec 18
imul rax, rdx                            48 0f af c2
cdq                                      99
cqo                                      48 99
idiv rcx                                 48 f7 f9
xor eax, eax                             31 c0
test rdi, rdi                            48 85 ff
cmp edi, 5                               83 ff 05
shl rax, 3                               48 c1 e0 03
sar rax, 63                              48 c1 f8 3f
call rax                                 ff d0
ret                                      c3
jmp qword ptr [8*rdi + 4202528]          ff 24 fd 20 20 40 00
cmovs eax, edi                           0f 48 c7
sete al                                  0f 94 c0
push rbp                                 55
pop rbp                                  5d
leave                                    c9
syscall                                  0f 05
int3                                     cc
nop                                      90
rep movsb byte ptr es:[rdi], byte ptr [rsi] f3 a4
endbr64                                  f3 0f 1e fa
```

Worked reading of one line: `mov rax, [rbx+rcx*8+16]` is `48 8b 44 cb 10`. `48` is REX.W; `8b` is `mov r, r/m`; `44` is ModRM `01 000 100` (mod=1: an 8-bit displacement follows; reg=`rax`; rm=100 means "a SIB byte follows"); `cb` is SIB `11 001 011` (scale=3, so ×8; index=`rcx`; base=`rbx`); `10` is the displacement 16. When the hexadecimal does not match what you expect, the likely cause is the REX prefix: `r8`-`r15` and `sil`/`dil` need one.

## C.5 Instructions that are not what they look like

| You see | It is | Why |
|---|---|---|
| `xor eax, eax` | `eax = 0` (and `rax = 0`) | shortest zeroing form |
| `lea eax, [rdi+rdi*4]` | `x * 5` | an address calculation used as arithmetic |
| `nop` (`90`), `nop dword ptr [rax+0]`, `data16 cs nop` | padding | between functions and before loop heads (alignment) |
| `endbr64` (`f3 0f 1e fa`) | Control-flow Enforcement marker | at the start of every indirect-call target in a default Ubuntu build; a NOP on older CPUs |
| `int3` (`cc`) | breakpoint, or padding between functions on Windows | a debugger writes it into code; so does MSVC after a function |
| `ud2` (`0f 0b`) | deliberate invalid instruction | `__builtin_trap`, unreachable paths |
| `call` to the next instruction | position-independent code in 32-bit programs | gets the instruction pointer; rare in x86-64 |
| `movabs rax, imm64` | a 64-bit constant | the only form with a full 64-bit immediate |

## C.6 Where to look things up

1. The instruction pages: SDM volume 2 (chapters 3 to 5, alphabetical, with encodings and the flags). Look the mnemonic up; read *Operation* (pseudo-code) and *Flags affected*.
2. The opcode map: SDM volume 2, appendix A. The condition codes: volume 1, appendix B.
3. The assembler's own opinion: `llvm-mc --show-encoding`, as above, or `objdump -d -M intel`; both are the arbiters of what a byte string means.
4. The ABI that decides which registers carry what: [Appendix D](D-system-v-amd64-calling-convention.md) (Linux) and [Appendix E](E-microsoft-x64-calling-convention.md) (Windows).
