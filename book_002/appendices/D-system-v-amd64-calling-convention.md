# Appendix D — System V AMD64 Calling Convention (Linux)

How functions pass arguments and results on x86-64 Linux, macOS and the BSDs. Official source: the *System V Application Binary Interface, AMD64 Architecture Processor Supplement*; the copy cached here is [x86-64-psabi-1.0.pdf](../../reference/manuals/vendor/x86-64-psabi-1.0.pdf) (version 1.0, older than the current draft: the rules below have not changed in ways that matter for reading code, but check the current version for corner cases). Rows marked **(ABI)** are from that document and *not re-run*; everything in a block of output was produced by `gcc` 15.2.0 compiling `samples/abi.c` and is re-checked by `make test`. Book 1 teaches this convention from the writing side: [Book 1, Chapter 9](../../book_001/chapters/09-functions/README.md). The Windows convention, which differs in almost every row, is [Appendix E](E-microsoft-x64-calling-convention.md).

## D.1 The rules in one table

| Item | Rule |
|---|---|
| Integer and pointer arguments | `rdi`, `rsi`, `rdx`, `rcx`, `r8`, `r9`, in that order **(ABI §3.2.3)** |
| Floating-point arguments | `xmm0` to `xmm7`, counted separately from the integer ones |
| More arguments | pushed on the stack, right to left; the first stack argument is at `[rsp+8]` on entry (above the return address) |
| Integer / pointer result | `rax`; a second 64-bit half in `rdx` |
| Floating-point result | `xmm0` (and `xmm1` for a second half) |
| Callee-saved (the function must restore them) | `rbx`, `rbp`, `r12`, `r13`, `r14`, `r15`, and `rsp` |
| Caller-saved (any call may destroy them) | `rax`, `rcx`, `rdx`, `rsi`, `rdi`, `r8` to `r11`, all `xmm` |
| Stack alignment | `rsp` is a multiple of 16 *at the `call` instruction*, so it is 8 modulo 16 on entry |
| Red zone | the 128 bytes below `rsp` belong to the function and are not touched by signal handlers **(ABI §3.2.2)**: a leaf function may use them without moving `rsp` |
| Variadic functions | the caller sets `al` to the number of vector registers used (an upper bound) |
| Small structures (16 bytes or less, integer fields) | split into the `rdi`..`r9` / `rax`:`rdx` registers by eightbyte **(ABI §3.2.3)** |
| Larger structures | the caller passes the address of space for the result as a hidden first argument (`rdi`) and the function returns that address in `rax` |
| Syscalls (the kernel's, not a function call) | number in `rax`; arguments in `rdi`, `rsi`, `rdx`, **`r10`**, `r8`, `r9`; result in `rax`; the `syscall` instruction destroys `rcx` and `r11` |

## D.2 What it looks like in code (all of it run)

Seven integer arguments: the first six come in registers and the seventh is read from the stack, at `[rsp+0x8]` because the return address is at `[rsp]`:

<!-- run: samples/dis.sh samples/out/abi-sysv.o seven -->
```text
add    rdi,rsi
add    rdi,rdx
add    rdi,rcx
add    rdi,r8
lea    rax,[rdi+r9*1]
add    rax,QWORD PTR [rsp+0x8]
ret
```

A 16-byte structure comes back in `rax` and `rdx`; the caller never sees a pointer. A 24-byte one is written through a hidden pointer that arrives in `rdi` (the real first argument, `x`, is therefore in `rsi`) and is returned in `rax`:

<!-- run: samples/dis.sh samples/out/abi-sysv.o make_pair -->
```text
lea    rax,[rdi+0x1]
mov    rdx,rax
mov    rax,rdi
ret
```

<!-- run: samples/dis.sh samples/out/abi-sysv.o make_big -->
```text
mov    rax,rdi
mov    QWORD PTR [rdi],rsi
lea    rdx,[rsi+0x1]
mov    QWORD PTR [rdi+0x8],rdx
add    rsi,0x2
mov    QWORD PTR [rdi+0x10],rsi
ret
```

A value that must survive a call lives in a callee-saved register, which the function saves and restores: here `rbx` holds `x` across `callee`.

<!-- run: samples/dis.sh samples/out/abi-sysv.o keep -->
```text
push   rbx
mov    rbx,rdi
call   5a <keep+0x9>
  reloc R_X86_64_PLT32 callee-0x4
add    rax,rbx
pop    rbx
ret
```

A call to a variadic function sets `eax` to the number of vector registers used (here one, the `double`), and the stack is kept 16-byte aligned by `sub rsp, 8` (the return address already took 8 bytes):

<!-- run: samples/dis.sh samples/out/abi-sysv.o say -->
```text
sub    rsp,0x8
mov    edi,0x0
  reloc R_X86_64_32 .rodata.str1.1
mov    eax,0x1
call   72 <say+0x13>
  reloc R_X86_64_PLT32 printf-0x4
add    rsp,0x8
ret
```

Floating-point arguments use `xmm0`..`xmm7` independently of the integer count (`scale(double x, int n, float y)` takes `x` in `xmm0`, `n` in `edi`, `y` in `xmm1`):

<!-- run: samples/dis.sh samples/out/abi-sysv.o scale -->
```text
movapd xmm2,xmm0
pxor   xmm0,xmm0
cvtsi2sd xmm0,edi
mulsd  xmm0,xmm2
cvtss2sd xmm1,xmm1
addsd  xmm0,xmm1
ret
```

## D.3 Linux system calls

The numbers are the kernel's table (`syscall_64.tbl`, cached as [syscall_64.tbl](../../reference/manuals/vendor/syscall_64.tbl)); the first few, taken from the cached file:

<!-- run: grep -E '^(0|1|2|3|9|39|41|42|59|60|257)[[:space:]]' ../../../../reference/manuals/vendor/syscall_64.tbl | tr -s '\t' ' ' -->
```text
0 common read sys_read
1 common write sys_write
2 common open sys_open
3 common close sys_close
9 common mmap sys_mmap
39 common getpid sys_getpid
41 common socket sys_socket
42 common connect sys_connect
59 64 execve sys_execve
60 common exit sys_exit - noreturn
257 common openat sys_openat
```

Notice `r10` where the function convention uses `rcx`: the `syscall` instruction itself overwrites `rcx` with the return address, so the kernel takes the fourth argument from `r10`. A C library wrapper does `mov r10, rcx` first. When you read a raw `syscall` in a binary, read the arguments from `rdi`, `rsi`, `rdx`, `r10`, `r8`, `r9` and the number from `eax`. [Chapter 14](../chapters/14-system-and-library-interfaces/README.md) uses this to recover what a program asks the kernel for.

## D.4 Reading a function's signature from its code

1. **How many integer arguments?** The highest of `rdi`, `rsi`, `rdx`, `rcx`, `r8`, `r9` read before being written (but beware: an unused argument leaves no trace, and `al` set before a call to an unknown function does not prove it is variadic).
2. **Floating-point arguments?** `xmm0`..`xmm7` read before written; `cvtss2sd` means a `float` argument, `cvtsi2sd` an integer converted.
3. **A struct result?** `rdi` stored to and returned in `rax`, or two halves in `rax`:`rdx`.
4. **Which registers does it preserve?** A `push rbx` / `pop rbx` pair is a callee-saved register being borrowed, not an argument.
5. **Stack arguments?** Reads at `[rsp+8]`, `[rsp+0x10]`, ... in a function that has not yet moved `rsp` (or `[rbp+0x10]` with a frame pointer).

[Chapter 11](../chapters/11-recovering-functions-and-interfaces/README.md) applies these steps to the case study.
