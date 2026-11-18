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

- I assembled every name in the table to check that `llvm-mc` accepts it (`mov name, name` for each register name above; no errors).
- The "role" column is convention, from the calling conventions of §C.6. Apart from `rsp`, the CPU forces few uses: `rax`/`rdx` for `div` and `mul`, `rcx` for shift counts and `rep`, and `rsi`/`rdi` for the string instructions.
- **The high-byte registers `ah`, `bh`, `ch`, `dh`** cannot be used in the same instruction as `sil`, `dil`, `bpl`, `spl`, or `r8b`–`r15b`. `llvm-mc` says: `can't encode 'ah' in an instruction requiring REX prefix` (tested with `mov ah, sil`, `mov ah, r8b`, `mov bh, dil`; `mov ah, al` is fine).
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

```gas
my_function:                    # entry: (rsp + 8) % 16 == 0
    push  rbp
    mov   rbp, rsp              # frame pointer (optional)
    push  rbx                   # save any callee-saved register you will use
    sub   rsp, 8                # keep rsp 16-aligned for calls made below
    ...
    add   rsp, 8
    pop   rbx                   # restore in reverse order
    pop   rbp
    ret
```

## C.6 Calling conventions

[Chapters 9 and 25] Two different conventions are in play. Do not mix them up.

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

### C.6.1 Calling the C library from assembly: a checklist

[Chapter 25] Before every `call` into C code:

1. **Arguments:** integers and pointers in `rdi rsi rdx rcx r8 r9`; `double`s in `xmm0`–`xmm7`; anything beyond that on the stack, pushed last-to-first. A 32-bit `int` argument: use the 32-bit register name (`edi`, `esi`, ...).
2. **Alignment:** `rsp` is a multiple of 16 at the `call`. At function entry `rsp ≡ 8 (mod 16)`; each `push` or `sub rsp, 8` flips it. An odd number of pushes (counting `push rbp`) is aligned.
3. **Variadic function** (`printf`, `sscanf`, ...): `al` = number of vector registers used (`xor eax, eax` if none, `mov eax, 1` for one `double`).
4. **Registers you need after the call** live in `rbx rbp r12–r15` (or on the stack), never in `rax rcx rdx rsi rdi r8–r11`.
5. **Result:** `rax` (32-bit `int`: `eax`; two integers in a 16-byte struct: `rax` and `rdx`); `double` in `xmm0`; a pointer result of `NULL` is 0.
6. **Linking:** use the compiler driver (`clang -o prog prog.o`), not bare `ld`; call with `call name@PLT`; reach library variables (`stdin`) with `[rip + name@GOTPCREL]`.

### C.6.2 Microsoft x64 (Windows), for comparison

| | System V AMD64 (Linux) | Microsoft x64 (Windows) |
|---|---|---|
| integer arguments | `rdi rsi rdx rcx r8 r9` | `rcx rdx r8 r9` |
| floating-point arguments | `xmm0`–`xmm7` | `xmm0`–`xmm3`, in the same position as the integer argument |
| shadow space | none | caller reserves **32 bytes** above the return address |
| callee-saved | `rbx rbp r12–r15` | `rbx rbp rdi rsi rsp r12–r15`, `xmm6–xmm15` |
| result | `rax` (`rdx`), `xmm0` | `rax`, `xmm0` |
| stack alignment | 16 at the `call` | 16 at the `call` |

(Source: Microsoft, *x64 calling convention* and *x64 software conventions*, learn.microsoft.com; the System V column is in §C.6 above. I confirmed the Windows entries against the Microsoft page; I confirmed by experiment under Wine that the stack is 8 off a multiple of 16 at a Windows program's entry point.)

## C.7 Operands and addressing

[Chapter 4 and 7] An operand is a register, an immediate (a number written in the instruction), or memory.

| Size keyword | Bytes | Register example | Use |
|---|---|---|---|
| `byte ptr` | 1 | `al` | `mov byte ptr [rip+x], 1` |
| `word ptr` | 2 | `ax` | `mov word ptr [rip+x], 1` |
| `dword ptr` ("double word") | 4 | `eax` | `mov dword ptr [rip+x], 1` |
| `qword ptr` ("quad word") | 8 | `rax` | `mov qword ptr [rip+x], 1` |

A size keyword is needed only when no register in the instruction says the size.

**Memory operand:** `[base + index*scale + displacement]`, where any part may be left out, `base` and `index` are 64-bit registers, and `scale` is **1, 2, 4, or 8**.

```gas
mov   al, [rdi]                     # one byte at the address in rdi
mov   eax, [table + rcx*4]          # 4-byte element number rcx of an array
movzx eax, byte ptr [rdi + 8]       # a field 8 bytes into a record
lea   rax, [rbx + rcx*2 + 5]        # arithmetic only: rax = rbx + 2*rcx + 5, no memory read
```

At most **one** operand of an instruction may be in memory.

## C.8 32-bit x86 (IA-32) and `int 0x80`

This book is 64-bit. Much older material, and some current embedded and legacy code, is **32-bit** x86 ("IA-32", "i386"). It is the same family of processors, so almost everything you learned carries over. This section lists what changes. [Chapter 2]

> **Look it up.** `man 2 syscall`, the architecture tables (the `i386` row: instruction `int $0x80`, number in `eax`, arguments `ebx ecx edx esi edi ebp`). The 32-bit system call numbers: `/usr/include/x86_64-linux-gnu/asm/unistd_32.h` or the kernel's [32-bit table](https://github.com/torvalds/linux/blob/master/arch/x86/entry/syscalls/syscall_32.tbl). The 32-bit function-call rules: the [System V Intel386 ABI](https://github.com/hjl-tools/x86-psABI/wiki/intel386-psABI-1.1.pdf), version 1.1, §2.2 *Function Calling Sequence* (Table 2.3, *Register Usage*; §2.2.3, *Parameter Passing and Returning Values*).

### What differs

| | **64-bit** (this book) | **32-bit** (older tutorials) |
|---|---|---|
| General registers | 16: `rax` ... `r15` | **8**: `eax`, `ebx`, `ecx`, `edx`, `esi`, `edi`, `ebp`, `esp` |
| Pointer / address size | 8 bytes | 4 bytes (a 4 GB address space) |
| `push`, `pop`, `call` move | 8 bytes | 4 bytes |
| Register names | `rax`, `eax`, `ax`, `al`, `sil`, `r8`../..`r15` | only `eax`, `ax`, `al`/`ah` style names: **no** `rax`, `r8`–`r15`, `sil`, `dil` (`llvm-mc` rejects them in `.code32`: `register %rax is only available in 64-bit mode`) |
| Enter the kernel | `syscall` | `int 0x80` |
| `write` / `exit` / `read` / `open` | 1 / 60 / 0 / 2 | **4 / 1 / 3 / 5** |
| System call arguments | `rdi`, `rsi`, `rdx`, `r10`, `r8`, `r9` | `ebx`, `ecx`, `edx`, `esi`, `edi`, `ebp` |
| System call number and result | `rax` | `eax` |
| Function arguments | first six in registers | **on the stack**, pushed in reverse order |
| Function result | `rax` (`rdx`) | `eax` (`edx` for the upper half of a 64-bit result) |
| Registers a function must preserve | `rbx`, `rbp`, `r12`–`r15`, `rsp` | `ebx`, `ebp`, `esi`, `edi`, `esp` |
| Scratch registers | `rax`, `rcx`, `rdx`, `rsi`, `rdi`, `r8`–`r11` | `eax`, `ecx`, `edx` |
| Assembler command | `llvm-mc -triple=x86_64-linux-gnu`, `ld` | `llvm-mc -triple=i386-linux-gnu`, `ld -m elf_i386` |

Everything else (flags, `cmp` and the jumps, `mov`, `add`, `lea`, `imul`, strings, the stack growing down, little-endian) works the same. I checked the register-name limits by assembling for `-triple=i386-linux-gnu`: `mov rax, rbx`, `mov r8d, 1`, `mov sil, 1`, and `push rax` are all rejected, while `eax`, `ax`, `al`, and `ah` are accepted. The 32-bit calling-convention rows come from Table 2.3 and §2.2.3 of the Intel386 ABI, and the system call rows from `syscall(2)` and the header `unistd_32.h`. A few more 32-bit call numbers (from the header): `close` 6, `brk` 45, `getpid` 20, `lseek` 19, `unlink` 10, `mmap2` 192, `getrandom` 355.

### The same program in 32-bit

[`hello32.asm`](../chapters/02-first-executable/hello32.asm), tested (`make hello32 && ./hello32` prints `Hello, world!`):

```gas
.intel_syntax noprefix

.globl _start
.data
message: .ascii "Hello, world!\n"
.equ length, . - message
.text
_start:
    mov eax, 4              # write  (64-bit: 1)
    mov ebx, 1              # fd
    mov ecx, offset message
    mov edx, offset length
    int 0x80
    mov eax, 1              # exit   (64-bit: 60)
    mov ebx, 0
    int 0x80
```

### The 32-bit function-call convention

[`cdecl32.asm`](../chapters/02-first-executable/cdecl32.asm), tested: `add3(1, 2, 3)` leaves `6` as the program's exit status. The arguments are pushed last-first, `call` pushes the return address, and the function finds the arguments just above it. In GDB, stopped at the first instruction of `add3` (I ran `x/4wx $esp`):

```text
          lower addresses
            +-----------------+
   esp ---> | return address  |   [esp]       0x08049019  (an address in this build)
            +-----------------+
            | a = 1           |   [esp + 4]   pushed last
            +-----------------+
            | b = 2           |   [esp + 8]
            +-----------------+
            | c = 3           |   [esp + 12]  pushed first
            +-----------------+
          higher addresses
```

In the example the *caller* removes the arguments after the call (`add esp, 12`), the way C code commonly does, and the function returns its result in `eax`. (Which side removes the arguments is part of the convention in use; I did not find a rule for it in the ABI text, so follow the documentation of the compiler you use.)

### Mixing the two: a trap

On a 64-bit Linux kernel, `int 0x80` still works, **even inside a 64-bit program**, but it always uses the **32-bit** interface: the 32-bit numbers, the 32-bit argument registers, and only the **low 32 bits** of each register. Two consequences, both tested:

1. A 64-bit program that loads `rax = 1` (64-bit `write`) and executes `int 0x80` actually calls **`exit`** (32-bit number 1). It prints nothing and exits with status 0, silently. That is the broken program `debugging/broken/02-int80-wrong-table`.
2. A buffer on the stack (address `0x7fffffffdba0`) is truncated to 32 bits, and the call fails with `-14` (`EFAULT`). It only seems to work when the data happens to have a low address, as static data does.

(Some kernels are built without 32-bit support; the one used here has `CONFIG_IA32_EMULATION=y`. If `./hello32` refuses to run on your system, that is the likely reason; it is not a problem with the program.)

### Porting 32-bit code to 64-bit: a checklist

1. `-triple=i386-linux-gnu` → `-triple=x86_64-linux-gnu`; drop `-m elf_i386`.
2. Pointers and addresses need the 64-bit register names (`mov rsi, offset message`, `lea rax, [rbx+rcx*4]`).
3. `int 0x80` → `syscall`; replace every system call number (§C.8 table, or the 64-bit header); rename the argument registers (`ebx, ecx, edx` → `rdi, rsi, rdx`).
4. Remember `syscall` destroys `rcx` and `r11` (§C.6).
5. Function arguments now travel in registers (§C.6); the stack must be 16-byte aligned at a `call`.
6. Write variables as `[rip + name]` (Chapter 4).
7. Re-check anything that assumed a 4-byte pointer or a 4-byte `push`.

Build and debug 32-bit programs with the same tools: `llvm-mc -filetype=obj -triple=i386-linux-gnu -g x.asm -o x.o`, `ld -m elf_i386 -o x x.o`, then `gdb ./x` (it shows `esp` and `eip`; the default disassembly flavor is AT&T, as always). Both build lines and GDB on a 32-bit program were tested.
