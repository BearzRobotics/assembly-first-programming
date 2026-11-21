# Appendix E — Microsoft x64 Calling Convention (Windows)

How functions pass arguments and results in 64-bit Windows programs. Official sources: Microsoft Learn, *x64 calling convention* and *x64 software conventions* (cached as [x64-calling-convention.md](../../reference/manuals/microsoft/x64-calling-convention.md) and [x64-software-conventions.md](../../reference/manuals/microsoft/x64-software-conventions.md), CC BY 4.0). Rows marked **(MS)** come from those pages and were *not re-run*. The blocks of output were produced by **mingw-w64 gcc**, which implements this convention for Windows targets; **it is not MSVC**, and this book did not run Microsoft's compiler. Evidence from a real Windows 11 machine is cited from [Chapter 20](../chapters/20-native-windows-debugging/README.md)'s stored transcripts. The Linux convention is [Appendix D](D-system-v-amd64-calling-convention.md); compare the two on the same source in [Chapter 23](../chapters/23-comparing-linux-and-windows-builds/README.md).

## E.1 The rules in one table

| Item | Rule |
|---|---|
| Integer and pointer arguments | `rcx`, `rdx`, `r8`, `r9`: only four **(MS)** |
| Floating-point arguments | `xmm0` to `xmm3`: the *position* decides, not the type: the second argument is `rdx` or `xmm1` and the other register of that slot is unused |
| More arguments | on the stack, after the shadow space |
| Shadow space ("home space") | the caller always reserves 32 bytes (`0x20`) above the return address for the callee to spill `rcx`, `rdx`, `r8`, `r9`, even when there are fewer than four arguments |
| First stack argument | at `[rsp+0x28]` on entry (return address 8 + shadow space 32) |
| Result | `rax` (integers, pointers, structures of 1, 2, 4 or 8 bytes); `xmm0` (floating point) |
| Larger structures | returned through a hidden pointer in `rcx` (all other arguments shift one place), returned in `rax` |
| Callee-saved | `rbx`, `rbp`, `rdi`, `rsi`, `rsp`, `r12` to `r15`, and `xmm6` to `xmm15` |
| Caller-saved | `rax`, `rcx`, `rdx`, `r8` to `r11`, `xmm0` to `xmm5` |
| Stack alignment | `rsp` is 16-byte aligned at the `call` |
| Red zone | **none**: nothing below `rsp` is safe |
| Variadic functions | a floating-point argument is passed in both the `xmm` register and the matching integer register; no count in `al` |
| `long` | **32 bits** (LLP64); `long long` and pointers are 64 bits |
| System calls | not a stable interface: the program calls `kernel32`/`ntdll` functions; see [Chapter 21](../chapters/21-windows-apis-and-runtime-behavior/README.md) |

The two differences that matter most when reading code: **`rdi` and `rsi` are callee-saved here** (they are argument registers in System V), and **there is a shadow space** (so `sub rsp, 0x20` or `0x28` appears in nearly every function that makes a call).

## E.2 What it looks like in code

The same source as [Appendix D](D-system-v-amd64-calling-convention.md), built with `x86_64-w64-mingw32-gcc -O1`. Seven arguments: four in registers, three on the stack, the fifth at `[rsp+0x28]`:

<!-- run: samples/dis.sh samples/out/abi-win.o seven -->
```text
add    rcx,rdx
add    rcx,r8
lea    rax,[rcx+r9*1]
add    rax,QWORD PTR [rsp+0x28]
add    rax,QWORD PTR [rsp+0x30]
add    rax,QWORD PTR [rsp+0x38]
ret
```

A 16-byte structure is **not** returned in registers: the caller passes a hidden pointer in `rcx`, and `x` arrives in `rdx`:

<!-- run: samples/dis.sh samples/out/abi-win.o make_pair -->
```text
mov    rax,rcx
mov    QWORD PTR [rcx],rdx
add    rdx,0x1
mov    QWORD PTR [rcx+0x8],rdx
ret
```

A function that makes a call reserves the shadow space (`sub rsp, 0x20`) even with one argument, and `rbx` is borrowed to keep `x` alive:

<!-- run: samples/dis.sh samples/out/abi-win.o keep -->
```text
push   rbx
sub    rsp,0x20
mov    rbx,rcx
call   66 <keep+0xd>
  reloc IMAGE_REL_AMD64_REL32 callee
add    rax,rbx
add    rsp,0x20
pop    rbx
ret
```

A call to a variadic function (`printf`) repeats the `double` in `rdx` as well as `xmm1`, and reserves `0x28` bytes (shadow space plus alignment):

<!-- run: samples/dis.sh samples/out/abi-win.o say -->
```text
sub    rsp,0x28
movq   rdx,xmm0
movupd xmm1,xmm0
lea    rcx,[rip+0x0]        # 83 <say+0x14>
  reloc IMAGE_REL_AMD64_REL32 .rdata
call   88 <say+0x19>
  reloc IMAGE_REL_AMD64_REL32 printf
add    rsp,0x28
ret
nop
nop
nop
```

The type sizes that differ (`__SIZEOF_LONG__` of the Windows target and of the Linux compiler):

<!-- run: echo "windows: $(x86_64-w64-mingw32-gcc -dM -E - </dev/null | grep ' __SIZEOF_LONG__ ')"; echo "linux:   $(gcc -dM -E - </dev/null | grep ' __SIZEOF_LONG__ ')" -->
```text
windows: #define __SIZEOF_LONG__ 4
linux:   #define __SIZEOF_LONG__ 8
```

## E.3 Evidence from a real Windows 11 machine

[Chapter 20](../chapters/20-native-windows-debugging/README.md) ran a program under `cdb`, WinDbg's console debugger, on Windows 11 (build 10.0.22631) and stopped at `KERNELBASE!WriteFile`, whose fifth argument (the `lpOverlapped` pointer) is the first stack argument. The stored transcript contains the command `dq @rsp+28 L1`, which reads that slot:

<!-- expect: grep -o 'dq @rsp+28 L1' ../../../chapters/20-native-windows-debugging/transcripts/windows-writefile.txt | head -1 => dq @rsp+28 L1 -->

(WinDbg prints numbers in hexadecimal by default, so `rsp+28` means `rsp+0x28`.) It also showed `r8=0000000000000021`, the third argument (`nNumberOfBytesToWrite`, 33 bytes), exactly where the table says.

## E.4 Reading a function's signature from its code

1. **How many arguments?** The highest of `rcx`, `rdx`, `r8`, `r9` read before being written; reads at `[rsp+0x28]` and above are stack arguments.
2. **A floating-point argument?** `xmm1` read where `rdx` is not means argument two is a `double` or `float`.
3. **A big structure result?** `rcx` stored through and returned in `rax`: the hidden pointer.
4. **Saved registers.** `push rsi` / `push rdi` are *saved*, not arguments (they are callee-saved here).
5. **Unwind data.** Every non-leaf function has `.pdata`/`.xdata` entries that describe its prologue exactly: see [Appendix G](G-pe-coff-reference.md) and [Chapter 20](../chapters/20-native-windows-debugging/README.md), which decode them.
