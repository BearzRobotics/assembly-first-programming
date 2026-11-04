# Appendix C — x86-64 Registers, Flags, Stack, and Calling Conventions

A cheat sheet. Keep it open while you work. Each section says where the facts come from; the sections of the book that teach them are named in brackets.

> **Look it up.** [Intel SDM](https://cdrdv2.intel.com/v1/dl/getContent/671200) Vol. 1: §3.4.1 *General-Purpose Registers* (and §3.4.1.1 in 64-bit mode), §3.4.3 *EFLAGS Register*, §3.5 *Instruction Pointer*, §6.2 *Stacks*. [System V AMD64 psABI](https://gitlab.com/x86-psabi/x86-64-abi): §3.2.2 *The Stack Frame*, §3.2.3 *Parameter Passing* (Figure 3.4, *Register Usage*), Appendix A.2.1 *Calling Conventions* (the Linux kernel interface). `man 2 syscall`.

## C.1 The general-purpose registers

x86-64 has sixteen 64-bit general-purpose registers. Each can be used in smaller pieces by using a different name. [Chapter 4]

| 64-bit | 32-bit | 16-bit | 8-bit low | 8-bit high | Typical role (by convention) | Kept across a `call`? |
|---|---|---|---|---|---|---|
| `rax` | `eax` | `ax` | `al` | `ah` | return value; system-call number; `div`/`mul` operand | no |
| `rbx` | `ebx` | `bx` | `bl` | `bh` | general; **callee-saved** | **yes** |
| `rcx` | `ecx` | `cx` | `cl` | `ch` | **4th argument**; shift count (`cl`); `rep` counter | no |
| `rdx` | `edx` | `dx` | `dl` | `dh` | **3rd argument**; 2nd return value; high half for `div`/`mul` | no |
| `rsi` | `esi` | `si` | `sil` | | **2nd argument**; source for `movs` | no |
| `rdi` | `edi` | `di` | `dil` | | **1st argument**; destination for `movs` | no |
| `rbp` | `ebp` | `bp` | `bpl` | | frame pointer (optional); **callee-saved** | **yes** |
| `rsp` | `esp` | `sp` | `spl` | | **stack pointer** | **yes** |
| `r8` | `r8d` | `r8w` | `r8b` | | **5th argument** | no |
| `r9` | `r9d` | `r9w` | `r9b` | | **6th argument** | no |
| `r10` | `r10d` | `r10w` | `r10b` | | scratch; **4th system-call argument** | no |
| `r11` | `r11d` | `r11w` | `r11b` | | scratch; destroyed by `syscall` | no |
| `r12`–`r15` | `r12d`–`r15d` | `r12w`–`r15w` | `r12b`–`r15b` | | general; **callee-saved** | **yes** |

Notes:

- I assembled every name in the table to check that NASM accepts it (68 names).
- The "role" column is convention, from the calling conventions of §C.6. Apart from `rsp`, the CPU forces few uses: `rax`/`rdx` for `div` and `mul`, `rcx` for shift counts and `rep`, and `rsi`/`rdi` for the string instructions.
- **The high-byte registers `ah`, `bh`, `ch`, `dh`** cannot be used in the same instruction as `sil`, `dil`, `bpl`, `spl`, or `r8b`–`r15b`. NASM says: `cannot use high byte register in this instruction` (tested with `mov ah, sil`, `mov ah, r8b`, `mov bh, dil`; `mov ah, al` is fine).
- **Other registers:** `rip` is the instruction pointer (§3.5); `rflags` holds the flags (§C.3); `xmm0`–`xmm15` are 128-bit registers for floating point and vector work (not used in this book's main chapters); `fs`/`gs` are segment registers (not needed here).

## C.2 How the parts of a register overlap

```text
  bit 63                              31              15      7      0
      [                        rax  (64 bits)                        ]
                                      [        eax (32 bits)         ]
                                                      [ ax (16 bits) ]
                                                      [  ah  ][  al  ]
```

`eax` is the low 32 bits of `rax`, `ax` the low 16, `al` the low 8, and `ah` bits 8 to 15. The same pattern holds for `rbx`, `rcx`, and `rdx`. (`rsi`, `rdi`, `rbp`, `rsp`, and `r8`–`r15` have `esi`/`si`/`sil` style names but no "high byte".)

### What a write does to the rest of the register

This is the rule that surprises everyone once. I tested each row on real instructions (with `rax`, `rbx`, `rcx`, `rdx` all starting at `0xffffffffffffffff`):

| Instruction | Result | Rule |
|---|---|---|
| `mov eax, 5` | `rax = 0x0000000000000005` | writing a **32-bit** register **zeroes the upper 32 bits** |
| `mov bx, 5` | `rbx = 0xffffffffffff0005` | writing a **16-bit** register leaves the rest unchanged |
| `mov cl, 5` | `rcx = 0xffffffffffffff05` | writing an **8-bit low** register leaves the rest unchanged |
| `mov dh, 5` | `rdx = 0xffffffffffff05ff` | writing a **high-byte** register changes only bits 8–15 |
| `mov esi, esi` | `rsi = 0x00000000ffffffff` | the standard way to *zero-extend* a 32-bit value in place |
| `movsxd r8, dword [m]` (m = `0xFFFFFFFF`) | `r8 = 0xffffffffffffffff` | **sign-extend** 32 → 64 |
| `movzx r9d, byte [m]` (m = `0xFF`) | `r9 = 0x00000000000000ff` | **zero-extend** 8 → 32 (and so to 64) |
| `movsx r10, byte [m]` (m = `0xFF`) | `r10 = 0xffffffffffffffff` | **sign-extend** 8 → 64 |

That is why compilers write `mov eax, 60` instead of `mov rax, 60`: same effect, shorter encoding.

## C.3 The flags register (`rflags`)

[Chapter 5] Most instructions that compute a result set the **status flags**; `mov` sets none.

| Flag | Bit | Name | Set (1) when… |
|---|---|---|---|
| `CF` | 0 | carry | an **unsigned** result did not fit (carry out, or borrow) |
| `PF` | 2 | parity | the low byte of the result has an even number of 1 bits |
| `AF` | 4 | auxiliary carry | carry out of bit 3 (used for decimal arithmetic; rarely needed) |
| `ZF` | 6 | zero | the result is zero |
| `SF` | 7 | sign | the top bit of the result is 1 |
| `OF` | 11 | overflow | a **signed** result did not fit |
| `DF` | 10 | direction | string instructions (`movs`, ...) go **backward**; must be clear (0) at function entry and return |
| `IF` | 9 | interrupt enable | managed by the operating system; ignore it |
| `TF` | 8 | trap | single-step mode (this is what the debugger uses) |

(The bit positions and meanings are from Intel SDM Vol. 1 §3.4.3. In GDB, `info registers eflags` shows names such as `[ CF ZF IF ]`, and the raw value, for example `0x246` = bits 1, 2, 6, 9: always-1 bit, `PF`, `ZF`, `IF`.)

## C.4 Conditional jumps

[Chapter 5] After `cmp a, b` (which computes `a − b` and keeps only the flags), a conditional jump tests the flags. Several names mean the same thing.

**Unsigned comparisons** (counts, sizes, addresses): "above" and "below".

| Jump | Also written | Jumps if… | Flags tested |
|---|---|---|---|
| `ja` | `jnbe` | a > b | `CF=0` and `ZF=0` |
| `jae` | `jnb`, `jnc` | a ≥ b | `CF=0` |
| `jb` | `jnae`, `jc` | a < b | `CF=1` |
| `jbe` | `jna` | a ≤ b | `CF=1` or `ZF=1` |

**Signed comparisons** (values that may be negative): "greater" and "less".

| Jump | Also written | Jumps if… | Flags tested |
|---|---|---|---|
| `jg` | `jnle` | a > b | `ZF=0` and `SF=OF` |
| `jge` | `jnl` | a ≥ b | `SF=OF` |
| `jl` | `jnge` | a < b | `SF≠OF` |
| `jle` | `jng` | a ≤ b | `ZF=1` or `SF≠OF` |

**Equality and single flags** (no signed/unsigned difference):

| Jump | Also written | Jumps if… | Flag |
|---|---|---|---|
| `je` | `jz` | equal / result zero | `ZF=1` |
| `jne` | `jnz` | not equal / not zero | `ZF=0` |
| `js` / `jns` | | result negative / not negative | `SF=1` / `SF=0` |
| `jo` / `jno` | | signed overflow / none | `OF=1` / `OF=0` |
| `jp` (`jpe`) / `jnp` (`jpo`) | | parity even / odd | `PF=1` / `PF=0` |
| `jrcxz` | | `rcx` is zero (no flags used) | |

The same conditions work with `set<cc>` (`sete`, `setl`, ... store 0 or 1 in a byte) and `cmov<cc>` (conditional move). Verified: I ran `cmp a, b` over 64 pairs of 32-bit values (including `0`, `0x7FFFFFFF`, `0x80000000`, `0xFFFFFFFF`) and checked 20 condition names against independent Python definitions of "unsigned above", "signed less", overflow, and parity: 1,280 checks, no mismatches. All 32 jump names in the tables assemble. The conditions agree with the `Jcc` entry of the Intel SDM (Vol. 2, *Jcc—Jump if Condition Is Met*).

## C.5 The stack

[Chapter 9] The stack **grows downward**: pushing moves `rsp` to a *lower* address. Each slot is 8 bytes.

| Instruction | Effect |
|---|---|
| `push x` | `rsp -= 8`; `[rsp] = x` |
| `pop x` | `x = [rsp]`; `rsp += 8` |
| `call f` | push the address of the next instruction; jump to `f` |
| `ret` | pop an address into `rip` |
| `leave` | `rsp = rbp`; `pop rbp` (undoes a standard prologue) |

```text
 higher addresses
   +-------------------------+
   | caller's frame ...      |
   | 7th argument, if any    |   [rbp + 16]            (arguments beyond the 6th)
   +-------------------------+
   | return address          |   [rbp + 8]             pushed by call
   +-------------------------+
   | saved rbp               |   [rbp]                 push rbp ; mov rbp, rsp
   +-------------------------+
   | local variables         |   [rbp - 8], [rbp - 16] ...   sub rsp, N
   | ...                     |
   +-------------------------+   <--- rsp
 lower addresses
```

**Alignment:** `rsp + 8` must be a multiple of 16 at the first instruction of a function. Equivalently, `rsp` must be a multiple of 16 just before a `call`. A leaf function may use the 128 bytes below `rsp` (the "red zone") without moving `rsp`. (psABI §3.2.2.)

Standard function skeleton:

```nasm
my_function:                    ; entry: (rsp + 8) % 16 == 0
    push  rbp
    mov   rbp, rsp              ; frame pointer (optional)
    push  rbx                   ; save any callee-saved register you will use
    sub   rsp, 8                ; keep rsp 16-aligned for calls made below
    ...
    add   rsp, 8
    pop   rbx                   ; restore in reverse order
    pop   rbp
    ret
```

## C.6 Calling conventions

[Chapters 9 and 20] Two different conventions are in play. Do not mix them up.

| | **Function call** (System V AMD64) | **System call** (Linux, `syscall`) |
|---|---|---|
| How you make it | `call function` | `syscall` instruction |
| What selects the service | the address of the function | the number in `rax` |
| Arguments 1–6 | `rdi`, `rsi`, `rdx`, **`rcx`**, `r8`, `r9` | `rdi`, `rsi`, `rdx`, **`r10`**, `r8`, `r9` |
| More arguments | on the stack | not allowed (at most 6) |
| Return value | `rax` (second one in `rdx`) | `rax`; a **negative** value is an **error**: it is `-errno` (for example `-9` is `EBADF`; see Appendix D) |
| Registers destroyed | `rax`, `rcx`, `rdx`, `rsi`, `rdi`, `r8`–`r11` (caller-saved) | `rax`, **`rcx`**, **`r11`** only |
| Registers preserved | `rbx`, `rbp`, `r12`–`r15`, `rsp` | everything else |
| Stack alignment | 16-byte at the `call` | not required |

Remember the one difference that trips people: the **4th argument** is `rcx` for a function but **`r10`** for a system call, because `syscall` itself uses `rcx` to save the return address (and `r11` to save the flags).

(Sources: psABI Figure 3.4 and Appendix A.2.1 item 2, "The kernel destroys registers %rcx and %r11"; `man 2 syscall`, the table of `x86-64` argument registers; Intel SDM Vol. 2 *SYSCALL—Fast System Call*.)

## C.7 Operands and addressing

[Chapter 4 and 7] An operand is a register, an immediate (a number written in the instruction), or memory.

| Size keyword (NASM) | Bytes | Register example | Use |
|---|---|---|---|
| `byte` | 1 | `al` | `mov byte [x], 1` |
| `word` | 2 | `ax` | `mov word [x], 1` |
| `dword` ("double word") | 4 | `eax` | `mov dword [x], 1` |
| `qword` ("quad word") | 8 | `rax` | `mov qword [x], 1` |

A size keyword is needed only when no register in the instruction says the size.

**Memory operand:** `[base + index*scale + displacement]`, where any part may be left out, `base` and `index` are 64-bit registers, and `scale` is **1, 2, 4, or 8**.

```nasm
mov   al,  [rdi]                    ; one byte at the address in rdi
mov   eax, [table + rcx*4]          ; 4-byte element number rcx of an array
movzx eax, byte [rdi + 8]           ; a field 8 bytes into a record
lea   rax, [rbx + rcx*2 + 5]        ; arithmetic only: rax = rbx + 2*rcx + 5, no memory read
```

At most **one** operand of an instruction may be in memory.
