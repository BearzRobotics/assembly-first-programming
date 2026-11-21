# Chapter 23 — Comparing Linux and Windows Builds

<!-- diagrams: 5 -->

**Prerequisites:** [Chapter 22](../22-investigating-windows-applications/README.md) (PE programs, imports, `pe.py`), [Chapter 4](../04-reading-disassembly/README.md) (reading disassembly), [Chapter 7](../07-recognizing-compiler-output/README.md) (compiler output and the Microsoft x64 convention in miniature), [Chapter 14](../14-system-and-library-interfaces/README.md) (system calls and library interfaces on Linux). Chapter 16 (PE/COFF internals) and Chapter 17 (linking and runtime resolution) of the book go with this one and are not repeated.

**By the end of this chapter you can:**
- Take one source and say, from the two binaries, which differences come from the **platform** and which from the compiler.
- Compare an ELF and a PE side by side: headers, sections, imports, entry code.
- Read the two x86-64 calling conventions in compiler output and predict a function's code on the other platform.
- Explain how the same operation (open, read, write) crosses into the operating system on each platform.
- Find the seam, the small set of functions in a program that touch the operating system.

## 23.0 What was run, and what was not

As in Chapter 22, every Windows binary here is **cross-built on Linux**. Each was run **three ways**: natively on Linux where it is a Linux program, under **Wine 10.0** (a compatibility layer with its own implementation of the Windows interfaces), and on a real **Windows 11 23H2** (10.0.22631.6199) virtual machine that the author could reach over `ssh`. The Wine runs are blocks you can re-run with `make test`. The Windows runs are **transcripts recorded on the virtual machine** in [`windows/`](windows/); [`vm_record.py`](vm_record.py) re-records them when the environment variables it names point at such a machine, and without them `make test` checks the recorded files. I label each result *run on Windows 11 23H2 (10.0.22631)*, *under Wine*, or **written from documentation, not run**. What does not depend on a run (headers, sections, imports, machine code) is a fact about the file.

<!-- run: cat windows/ver.txt -->
```text
Microsoft Windows [Version 10.0.22631.6199]
```

<!-- expect: clang --version | head -1 => 21.1.8 -->
<!-- expect: gcc --version | head -1 => 15.2.0 -->
<!-- expect: x86_64-w64-mingw32-gcc --version | head -1 => 13-win32 -->

The compilers: **clang 21.1.8** builds the program for both platforms (for Windows with the target `x86_64-w64-mingw32`, which uses MinGW-w64's headers and libraries, so the C runtime is `msvcrt.dll`). **gcc 15.2.0** builds the Linux version and **MinGW-w64's gcc 13-win32** the Windows one. Using clang for both is what makes a comparison fair: when the *same compiler* produces both, differences come from the platform. The gcc builds are there for Exercise 5, to see how much a different compiler changes.

## 23.1 One source, four binaries

The program is `wcount`: it counts the lines, words and bytes of a file and prints an FNV-1a checksum of its bytes. It has one portable core and two small platform layers:

```text
        samples/wcount.c                        the core: count_text(), main(), printf
        (counting, checksum, report)            it calls only the functions of plat.h
                 │
                 │  plat.h:  plat_read_file(path, buf, cap)   plat_name()   plat_binary_stdout()
                 │
        ┌────────┴──────────────────────────┐
        ▼                                   ▼
  samples/plat_linux.c                samples/plat_win.c
  open / read / close                 CreateFileA / ReadFile / CloseHandle
  (POSIX, through libc)               (Win32, through KERNEL32.dll)
        │                                   │
        ▼                                   ▼
  out/linux/wcount-clang                out/windows/wcount-clang.exe
  out/linux/wcount-gcc                  out/windows/wcount-gcc.exe
```

`make` builds all four, plus the compiled-but-not-linked `out/abi-*.o` files of section 23.4 and the challenge programs. The reader's work is on the binaries; the source of `wcount` is the answer key and I quote it only where the chapter reveals it.

The two platforms give the same answers on the same file (the Windows one ran under Wine):

<!-- run: ./out/linux/wcount-clang samples/sample.txt -->
```text
wcount (linux): 4 lines, 15 words, 74 bytes, sum cbad3bb8
```
<!-- run: WINEDEBUG=-all wine out/windows/wcount-clang.exe samples/sample.txt -->
```text
wcount (windows): 4 lines, 15 words, 74 bytes, sum cbad3bb8
```
<!-- run: WINEDEBUG=-all wine out/windows/wcount-gcc.exe samples/sample.txt -->
```text
wcount (windows): 4 lines, 15 words, 74 bytes, sum cbad3bb8
```

The same program, built the same way, on the real Windows 11 machine (*run on Windows 11 23H2 (10.0.22631)*; `exit=` is cmd's `%errorlevel%`), clang build first and gcc build second:

<!-- run: cat windows/wcount.txt -->
```text
wcount (windows): 4 lines, 15 words, 74 bytes, sum cbad3bb8
exit=0
wcount (windows): 4 lines, 15 words, 74 bytes, sum cbad3bb8
exit=0
```

The only difference between the platforms is the platform name, which the program asks its platform layer for. The rest of the chapter asks how different the two programs are *inside*.

## 23.2 The files side by side

<!-- run: file out/linux/wcount-clang out/windows/wcount-clang.exe | sed 's/, BuildID.*//; s/, interpreter.*//; s/, for GNU.*//; s/, not stripped//' -->
```text
out/linux/wcount-clang:       ELF 64-bit LSB pie executable, x86-64, version 1 (SYSV), dynamically linked
out/windows/wcount-clang.exe: PE32+ executable for MS Windows 6.00 (console), x86-64, 16 sections
```

An ELF **PIE** (a position-independent executable, which the kernel loads at a random address) and a PE32+ console program, which has a fixed preferred **image base** and a relocation table in case that address is taken. The headers say the same things in different places:

<!-- run: readelf -h out/linux/wcount-clang | grep 'Type\|Entry\|Machine' -->
```text
  Type:                              DYN (Position-Independent Executable file)
  Machine:                           Advanced Micro Devices X86-64
  Entry point address:               0x10b0
```
<!-- run: python3 ../22-investigating-windows-applications/pe.py headers out/windows/wcount-clang.exe | grep -v '^section' -->
```text
machine     0x8664 (x86-64)
format      PE32+
subsystem   3 (console)
image base  0x140000000
entry rva   0x1420
dll         no
```

| What | ELF | PE |
|---|---|---|
| Magic | `\x7fELF` at offset 0 | `MZ` at offset 0, then the offset of `PE\0\0` |
| CPU | `e_machine` (62 = x86-64) | `Machine` (0x8664) |
| Entry | `e_entry`, an address (relative to the load base for a PIE) | `AddressOfEntryPoint`, an RVA (relative to the image base) |
| Preferred base | none for a PIE; 0x400000 for a non-PIE | `ImageBase` (0x140000000 here) |
| What it is | `e_type` (EXEC, DYN) | characteristics flags (the DLL flag) and the subsystem (console 3, GUI 2) |
| Map for the loader | **program headers** (segments) | **section table** (the loader maps sections by their RVA) |
| Map for tools | **section headers** | the same section table |

What the loader sees, drawn for the two files (not to scale):

```text
   ELF (PIE)                                      PE32+
   ┌─────────────────────────┐                    ┌─────────────────────────┐
   │ ELF header   (e_entry)  │                    │ DOS header "MZ" + stub  │ ← e_lfanew points down
   ├─────────────────────────┤                    ├─────────────────────────┤
   │ program headers         │ ← the loader       │ "PE\0\0" + file header   │
   │   LOAD, DYNAMIC, ...    │   maps segments    │ optional header         │ ← entry, image base,
   ├─────────────────────────┤                    │   data directories      │   subsystem, imports
   │ .text  .rodata  .data   │                    ├─────────────────────────┤
   │ .dynsym .got .plt ...   │                    │ section table           │ ← loader maps these
   ├─────────────────────────┤                    ├─────────────────────────┤
   │ section headers         │ ← tools only       │ .text  .rdata  .data    │
   └─────────────────────────┘                    │ .pdata .reloc ...       │
                                                  └─────────────────────────┘
```

The sections that hold the same kinds of thing carry different names:

<!-- run: readelf -SW out/linux/wcount-clang | awk '$2 ~ /^\./ {printf "%s ", $2} END {print ""}' -->
```text
.init .plt .plt.got .text .fini .rodata .eh_frame_hdr .eh_frame .note.gnu.property .note.ABI-tag .init_array .fini_array .dynamic .got .got.plt .data .bss .comment .symtab .strtab .shstrtab
```
<!-- run: python3 ../22-investigating-windows-applications/pe.py headers out/windows/wcount-clang.exe | awk '/^section/ {printf "%s ", $2} END {print ""}' -->
```text
.text .rdata .buildid .data .pdata .tls .reloc /4 /50 /116 /92 /104 /76 /34 /18 /65
```

| Content | ELF | PE |
|---|---|---|
| Code | `.text` (+ `.init`, `.fini`, `.plt`) | `.text` |
| Constants, strings | `.rodata` | `.rdata` |
| Initialized data | `.data` | `.data` |
| Zero-filled data | `.bss` | (in `.data`'s virtual size here) |
| Imports | `.dynsym`, `.dynstr`, `.rela.plt`, `.got` (`.plt`) | the import directory and the IAT (this linker puts them in `.rdata`; MinGW's `ld` makes `.idata`) |
| Exception/unwind data | `.eh_frame`, `.eh_frame_hdr` | `.pdata` (the function table); the unwind records are elsewhere in the image |
| Relocations | `.rela.dyn` | `.reloc` |
| Debug and symbols | `.symtab`, `.strtab`, `.comment` | a COFF symbol table (outside the sections this tool prints) or an external PDB |

The names that start with `/` are sections whose long names (more than eight characters, for instance `.debug_info`) are stored in the COFF string table, and the section table refers to them by offset: debug data from the runtime's libraries, which `pe.py` does not resolve. Not everything lines up: this Windows binary has no `.bss` section of its own: the linker folded the zero-filled data into `.data`, whose size (`0x10c80`) is mostly the C runtime's. The Linux build is 16 KB and the Windows build is 240 KB, **because the MinGW runtime is linked in statically** while glibc is a shared library that the Linux program only names:

<!-- run: ls -l out/linux/wcount-clang out/windows/wcount-clang.exe | awk '{print $5, $9}' -->
```text
16552 out/linux/wcount-clang
240128 out/windows/wcount-clang.exe
```

Size is a fact about the *build*, not about the platform: a Windows program built against the Microsoft C runtime (the `ucrt` DLLs) is as small as the Linux one. Do not report "the Windows version is fifteen times bigger" as a finding.

## 23.3 Imports: what each program asks its libraries for

On Linux the program names its libraries in the dynamic section and its functions in the dynamic symbol table:

<!-- run: readelf -d out/linux/wcount-clang | grep NEEDED | sed 's/^ *0x[0-9a-f]* //' -->
```text
(NEEDED)             Shared library: [libc.so.6]
```
<!-- run: nm -D --undefined-only out/linux/wcount-clang | awk '{print $2}' | sed 's/@.*//' | tr '\n' ' '; echo -->
```text
close __cxa_finalize fprintf fwrite __gmon_start__ _ITM_deregisterTMCloneTable _ITM_registerTMCloneTable __libc_start_main open printf read stderr strcmp
```

Apart from the weak start-up hooks (`__gmon_start__`, `_ITM_registerTMCloneTable`, `_ITM_deregisterTMCloneTable`, `__cxa_finalize`), every name in that list is a **libc** function or variable (`stderr`): `open`, `read` and `close` are libc's wrappers of system calls, `fprintf`, `fwrite`, `printf` and `strcmp` are libc proper, and `__libc_start_main` starts the program. The program makes no system call itself. On Windows:

<!-- run: python3 ../22-investigating-windows-applications/pe.py imports out/windows/wcount-clang.exe | grep -v '^    ' -->
```text
KERNEL32.dll (16)
msvcrt.dll (35)
```
<!-- run: python3 ../22-investigating-windows-applications/pe.py imports out/windows/wcount-clang.exe | grep -w 'CreateFileA\|ReadFile\|CloseHandle' -->
```text
    CloseHandle
    CreateFileA
    ReadFile
```

The platform layer's three calls became `CreateFileA`, `ReadFile` and `CloseHandle` from `KERNEL32.dll`, and everything else (`printf`, `strcmp`, `__getmainargs`) comes from `msvcrt.dll`, the C runtime. The two import lists have the same two-layer shape: a *language* library (`libc.so.6`, `msvcrt.dll`) and, in the Windows case, a *system* library (`KERNEL32.dll`) that the platform layer uses directly. On Linux there is no direct equivalent in the import list because the system call interface is the kernel's, not a library's (next section).

## 23.4 Calling conventions

[Chapter 7](../07-recognizing-compiler-output/README.md) showed the Microsoft x64 convention in one function. Here is the comparison with the System V AMD64 convention, from documentation first, then from compiler output. The two conventions, in the parts that matter for reading code:

| | System V AMD64 (Linux) | Microsoft x64 (Windows) |
|---|---|---|
| Integer/pointer arguments | `rdi`, `rsi`, `rdx`, `rcx`, `r8`, `r9` | `rcx`, `rdx`, `r8`, `r9` |
| Floating-point arguments | `xmm0`-`xmm7` | `xmm0`-`xmm3` (shared position with the integer registers) |
| More arguments | on the stack | on the stack, **after 32 bytes of shadow space** |
| Return value | `rax` (`rdx` for the second half of 16 bytes) | `rax` (or `xmm0`); a result larger than 8 bytes through a hidden pointer |
| Callee-saved | `rbx`, `rbp`, `r12`-`r15` | `rbx`, `rbp`, `rdi`, `rsi`, `r12`-`r15` and `xmm6`-`xmm15` |
| Red zone | 128 bytes below `rsp` that a leaf function may use | none |
| Structure arguments | up to 16 bytes in registers, larger ones copied to the stack | 1, 2, 4 or 8 bytes in a register, anything else by a pointer to a caller-made copy |
| `long` | 64 bits (LP64) | **32 bits** (LLP64); `long long` and pointers are 64 |

This table is from the two ABI documents (the System V psABI for x86-64, and Microsoft's "x64 calling convention" page); the rest of the section checks each row in compiler output, compiling [`samples/abi.c`](samples/abi.c) with the *same clang* for `x86_64-linux-gnu` and `x86_64-pc-windows-msvc`. [`show.sh`](show.sh) prints one function's instructions.

<!-- expect: ls out/abi-*.o | wc -l => 2 -->

**Six integer arguments.** `sum6(a, b, c, d, e, f)`:

<!-- run: ./show.sh out/abi-x86_64-linux-gnu.o sum6 -->
```text
add	rsi, rdi
lea	rax, [rdx + rcx]
add	rax, rsi
add	rax, r8
add	rax, r9
ret
```
<!-- run: ./show.sh out/abi-x86_64-pc-windows-msvc.o sum6 -->
```text
add	rcx, rdx
lea	rax, [r8 + r9]
add	rax, rcx
add	rax, qword ptr [rsp + 0x28]
add	rax, qword ptr [rsp + 0x30]
ret
```

On Linux, all six arguments are in registers (`rdi`, `rsi`, `rdx`, `rcx`, `r8`, `r9`). On Windows only four are: `rcx`, `rdx`, `r8`, `r9`, and the fifth and sixth are read from `[rsp + 0x28]` and `[rsp + 0x30]`. The `0x28` is the return address (8) plus the **shadow space** (32 bytes) that the caller reserved for the callee to spill the four register arguments; the first stack argument is above both. Seeing `[rsp + 0x28]` in a function that has not touched `rsp` (no `push`, no `sub rsp`) means "the fifth argument", the Microsoft counterpart of `[rsp + 8]` on Linux.

```text
   System V: sum8(a, b, c, d, e, f, g, h)           Microsoft x64: the same call
   rdi=a rsi=b rdx=c rcx=d r8=e r9=f                 rcx=a rdx=b r8=c r9=d

   stack at function entry                           stack at function entry
   ┌──────────────┐ rsp+0x10  h                      ┌──────────────┐ rsp+0x40  h
   ├──────────────┤ rsp+0x08  g                      ├──────────────┤ rsp+0x38  g
   ├──────────────┤ rsp       return address         ├──────────────┤ rsp+0x30  f
   └──────────────┘                                  ├──────────────┤ rsp+0x28  e
                                                     ├──────────────┤ rsp+0x20  home of r9
                                                     ├──────────────┤ rsp+0x18  home of r8
                                                     ├──────────────┤ rsp+0x10  home of rdx
                                                     ├──────────────┤ rsp+0x08  home of rcx
                                                     ├──────────────┤ rsp       return address
                                                     └──────────────┘   (the four "home" slots
                                                                         are the shadow space)
```

**A structure returned by value.** `make_pair` returns a 16-byte struct `{a + 1, b + 2}`:

<!-- run: ./show.sh out/abi-x86_64-linux-gnu.o make_pair -->
```text
lea	rax, [rdi + 0x1]
lea	rdx, [rsi + 0x2]
ret
```
<!-- run: ./show.sh out/abi-x86_64-pc-windows-msvc.o make_pair -->
```text
mov	rax, rcx
inc	rdx
mov	qword ptr [rcx], rdx
add	r8, 0x2
mov	qword ptr [rcx + 0x8], r8
ret
```

On Linux the two halves come back in `rax` and `rdx`, and nothing else happens. On Windows the caller passes a **hidden first argument**, the address where the result is to be stored, in `rcx`; the real arguments move up one register (`a` is in `rdx`, `b` in `r8`), the function stores both halves through `rcx` and returns that pointer in `rax`. When you see a Windows function that "returns a value" but writes through `rcx` and puts `rcx` into `rax`, the first argument is invisible in the source. A decompiler that does not know this shows a function with one more argument than the C has.

**A structure passed by value.** `take_triple` takes a 24-byte struct:

<!-- run: ./show.sh out/abi-x86_64-linux-gnu.o take_triple -->
```text
mov	rcx, qword ptr [rsp + 0x10]
add	rcx, rcx
add	rcx, qword ptr [rsp + 0x8]
mov	rax, qword ptr [rsp + 0x18]
lea	rax, [rax + 2*rax]
add	rax, rcx
ret
```
<!-- run: ./show.sh out/abi-x86_64-pc-windows-msvc.o take_triple -->
```text
mov	rdx, qword ptr [rcx + 0x8]
add	rdx, rdx
add	rdx, qword ptr [rcx]
mov	rax, qword ptr [rcx + 0x10]
lea	rax, [rax + 2*rax]
add	rax, rdx
ret
```

On Linux the caller copied the 24 bytes onto the stack and the function reads them at `[rsp + 8]`, `[rsp + 0x10]`, `[rsp + 0x18]`. On Windows the caller made a copy and passed its **address** in `rcx`, so the function reads `[rcx]`, `[rcx + 8]`, `[rcx + 0x10]`. The pattern in the Windows code (`mov rdx, [rcx + 8]` followed by arithmetic) looks like an array or struct accessed through a pointer argument, and in the source it is a struct *by value*.

**The red zone and the shadow space.** `leaf` has a local array of four 64-bit values and calls nothing:

<!-- run: ./show.sh out/abi-x86_64-linux-gnu.o leaf | head -4 -->
```text
xor	eax, eax
lea	rcx, [rdi + rax]
mov	qword ptr [rsp + 8*rax - 0x28], rcx
inc	rax
```
<!-- run: ./show.sh out/abi-x86_64-pc-windows-msvc.o leaf | head -4 -->
```text
sub	rsp, 0x28
xor	eax, eax
lea	rdx, [rcx + rax]
mov	qword ptr [rsp + 8*rax], rdx
```

The Linux code stores to `[rsp + 8*rax - 0x28]`: below `rsp`, which has not moved. That is the **red zone**, 128 bytes below the stack pointer that the System V ABI guarantees nothing will clobber (no signal handler or interrupt writes there), so leaf functions skip the `sub rsp`/`add rsp` pair. The Windows convention has no red zone, and the function reserves its locals with `sub rsp, 0x28`: the 32 bytes of the array plus 8 so that `rsp` is 16-byte aligned (clang 21 chose that; the clang 23.1.5 that is installed on the Windows machine compiled the same file natively and reserved only `0x20`, because a leaf function never needs the alignment: *the exact amount is the compiler's choice*, the `sub` is the platform's rule):

<!-- run: sed -n '/== leaf/,/== keep/p' windows/abi.txt | head -3 -->
```text
== leaf
sub	rsp, 0x20
xor	eax, eax
```

An unmoved `rsp` with memory references below it is a Linux leaf function.

**Compiled on Windows.** Cross-compiling for `x86_64-pc-windows-msvc` is not the same as compiling on Windows, so I also compiled `abi.c` **on the Windows machine** with its own clang (*run on Windows 11 23H2 (10.0.22631)*, clang 23.1.5, native target `x86_64-pc-windows-msvc`) and disassembled the object there. For six of the seven functions (`sum6`, `make_pair`, `take_triple`, `keep`, `long_bits`, `stats_size`) the instructions are identical to the clang 21 cross-compiled listings in this section; `leaf` differs only in the `0x20` above. The check script compares them instruction by instruction. The convention is the platform's, and a different compiler version, on a different host, applies it the same way:

<!-- run: head -3 windows/abi.txt -->
```text
clang version 23.1.5
== sum6
add	rcx, rdx
```

**Callee-saved registers.** `keep` calls `ext` three times and needs `a`, `b` and `c` afterwards:

<!-- run: ./show.sh out/abi-x86_64-linux-gnu.o keep | head -9 -->
```text
push	r15
push	r14
push	r13
push	r12
push	rbx
mov	rbx, rdx
mov	r14, rsi
mov	r15, rdi
call	0x197 <keep+0x17>
```
<!-- run: ./show.sh out/abi-x86_64-pc-windows-msvc.o keep | head -9 -->
```text
push	r15
push	r14
push	rsi
push	rdi
push	rbx
sub	rsp, 0x20
mov	rsi, r8
mov	rdi, rdx
mov	rbx, rcx
```

Linux saves `r15`, `r14`, `r13`, `r12`, `rbx`; Windows saves `r15`, `r14`, `rsi`, `rdi`, `rbx`, and then executes `sub rsp, 0x20`: the shadow space for the calls it makes. `rsi` and `rdi` are argument registers on Linux, callee-saved on Windows: a function that pushes them at its start is, with a very high probability, Microsoft x64 code (and it moves its arguments into them: `mov rsi, r8`, `mov rdi, rdx`, `mov rbx, rcx`, the first three arguments of the Windows convention, where the Linux function does `mov rbx, rdx`, `mov r14, rsi`, `mov r15, rdi`). Together with the `sub rsp, 0x20` (every function that calls another has it) that is the fastest way to tell the two conventions apart in a stripped function.

**`long`.** The last row of the table is a trap for anyone who reads types off registers. The same C `long`:

<!-- run: ./show.sh out/abi-x86_64-linux-gnu.o long_bits -->
```text
mov	eax, 0x40
ret
```
<!-- run: ./show.sh out/abi-x86_64-pc-windows-msvc.o long_bits -->
```text
mov	eax, 0x20
ret
```
<!-- run: ./show.sh out/abi-x86_64-linux-gnu.o stats_size -->
```text
mov	eax, 0x20
ret
```
<!-- run: ./show.sh out/abi-x86_64-pc-windows-msvc.o stats_size -->
```text
mov	eax, 0x10
ret
```

`0x40` and `0x20` are 64 and 32: a `long` is 64 bits on Linux and 32 bits on Windows. A structure of three `long` and an `unsigned` is 32 bytes on Linux (three 8-byte fields, a 4-byte field and 4 bytes of padding) and 16 bytes on Windows. The same source gives structures with different **layouts**: if you recover a structure on one platform ([Chapter 12](../12-reconstructing-data-structures/README.md)), do not assume the offsets on the other. It also shows in `wcount`: its `count_text` stores `inc qword ptr [rdx]` on Linux and `inc dword ptr [r8]` on Windows for the same line, `s->lines++`.

## 23.5 System calls and APIs

Run the Linux build under `strace` and keep what concerns the file (the dynamic loader's own `openat` and `read` calls for libc are filtered out):

<!-- run: strace -e trace=openat,read,write,exit_group ./out/linux/wcount-clang samples/sample.txt 2>&1 >/dev/null | grep -v 'ELF\|libc\|ld.so\|exited' -->
```text
openat(AT_FDCWD, "samples/sample.txt", O_RDONLY) = 3
read(3, "the quick brown fox\njumps over\tt"..., 65536) = 74
read(3, "", 65462)                      = 0
write(1, "wcount (linux): 4 lines, 15 word"..., 58) = 58
exit_group(0)                           = ?
```

```text
   Linux                                          Windows
   wcount (plat_read_file)                        wcount.exe (plat_read_file)
        │ call open@plt                                │ call [__imp_CreateFileA]
        ▼                                              ▼
   libc.so.6   open() wrapper                     KERNEL32.dll   CreateFileA
        │ syscall  (rax = 257, openat)                 │
        │                                              ▼
        │                                         KERNELBASE.dll   (the real function)
        │                                              │
        │                                              ▼
        │                                         ntdll.dll   NtCreateFile
        ▼                                              │ syscall  (number varies by version)
   ┌───────────────┐                              ┌────┴──────────┐
   │ Linux kernel  │                              │ Windows kernel│
   └───────────────┘                              └───────────────┘
```

The Windows column is the layering that Chapter 22 (section 22.10) read in the system DLLs of the Windows 11 machine. The last step there is a stub in `ntdll.dll`:

<!-- run: head -9 ../22-investigating-windows-applications/windows/ntdll-stubs.txt -->
```text
NtWriteFile:
    mov	r10, rcx
    mov	eax, 0x8
    test	byte ptr [0x7ffe0308], 0x1
    jne	<ZwWriteFile+0x15>
    syscall
    ret
    int	0x2e
    ret
```

`NtWriteFile` is system call `0x8` **on this build, 10.0.22631.6199, and I looked at no other**; Microsoft's documentation says the numbers change between versions (from documentation, not run), which is why programs call `ntdll` and not the instruction. Each line of the `strace` output above is one system call that the C library made on the program's behalf: `openat(AT_FDCWD, "samples/sample.txt", O_RDONLY) = 3`: `open` in the source, the file descriptor 3 as the result; two `read` calls, the second of which returns 0, the end of the file; the single `write` of 58 bytes (the report, flushed when the program exits) and `exit_group(0)`. A **file descriptor** is a small integer, and what the kernel does for each call is determined by a number in `rax`: a stable interface that [Book 1, Chapter 2](../../../book_001/chapters/02-first-executable/README.md) uses directly, with no library.

On Windows the program's three calls are `CreateFileA`, `ReadFile` and `CloseHandle`, in the import table (section 23.3). What differs is not only the names:

| | Linux | Windows |
|---|---|---|
| The interface the program uses | the system call numbers, through libc | the Win32 API (`KERNEL32.dll`), names and ordinals |
| The interface the *kernel* has | stable, documented, the same for every program | `NtCreateFile`, `NtReadFile` in `ntdll.dll`; the system call **numbers change between Windows versions** (from documentation); `NtWriteFile` is `0x8` on Windows 11 23H2 build 10.0.22631.6199 (run there) |
| What a file is | an `int` file descriptor (0, 1, 2 for the standard streams) | an opaque `HANDLE` (pointer-sized; `GetStdHandle` returns the standard ones) |
| Error reporting | -1 and `errno` (a thread-local variable) | a failure value (`INVALID_HANDLE_VALUE`, 0) and `GetLastError()` |
| Open a file | `open(path, O_RDONLY)` | `CreateFileA(path, GENERIC_READ, FILE_SHARE_READ, NULL, OPEN_EXISTING, FILE_ATTRIBUTE_NORMAL, NULL)`: seven arguments, so two on the stack |
| End of a program | `exit_group` | `ExitProcess` |
| Allocate memory | `mmap`, `brk` | `VirtualAlloc`, `HeapAlloc` |
| Start a program | `fork` + `execve` | `CreateProcess` |

**Failure.** What the two platforms report when a call fails is part of the interface. On Windows I asked `CreateFileA` directly (a PowerShell script, [`vm/probe.ps1`](vm/probe.ps1), calling the API on the Windows machine; *run on Windows 11 23H2 (10.0.22631)*) about a file that does not exist and about a directory, with and without the flag `FILE_FLAG_BACKUP_SEMANTICS` (`0x02000000`):

<!-- run: cat windows/createfile.txt -->
```text
nosuch flags=0x80: INVALID_HANDLE_VALUE, GetLastError=2
samples flags=0x80: INVALID_HANDLE_VALUE, GetLastError=5
samples flags=0x2000080: a handle, GetLastError=0
```

Error 2 is `ERROR_FILE_NOT_FOUND` and error 5 is `ERROR_ACCESS_DENIED` (the numbers are from `winerror.h`): opening a directory as if it were a file is refused, and the documented way to get a handle on a directory is the backup-semantics flag. On Linux the same experiment gave a different shape (section 23.1's `strace`, Exercise 3): the `open` of a directory succeeds and the `read` fails with `EISDIR`. `wcount` is the same on both, because the platform layer turns both failures into the same -1:

<!-- run: cat windows/errors.txt -->
```text
wcount: cannot read nosuch
exit=1
wcount: cannot read samples
exit=1
```

A reverse engineer on Linux can see **every** interaction with the kernel by watching system calls (`strace`, Chapter 14); on Windows the equivalent level of detail is below the API, at the `ntdll` call, and the API-level and system-call-level views of one program differ (Chapter 22, section 22.10). When a Linux program statically linked to its libc is stripped, you find its calls by the `syscall` instruction and the number in `eax`; when a Windows program is stripped, you find them by the import names, which is easier, unless the program resolves them itself at run time (Chapter 27 has samples that do).

## 23.6 Shared libraries and DLLs

Both programs call library functions through a table that the loader fills. On Linux the call goes to the **PLT** (procedure linkage table), whose entries jump through the **GOT** (global offset table); on Windows the call goes straight through the **IAT** (import address table):

<!-- run: ./show.sh out/linux/wcount-clang plat_read_file | grep call -->
```text
call	0x1080 <open@plt>
call	0x1040 <close@plt>
call	0x1050 <read@plt>
call	0x1040 <close@plt>
```
<!-- run: ./show.sh out/windows/wcount-clang.exe plat_read_file | grep call -->
```text
call	qword ptr [rip + 0x8c39] # 0x14000a2dc <__imp_CreateFileA>
call	rbp
call	r13
call	qword ptr [rip + 0x8b9f] # 0x14000a2d4 <fthunk>
```

`call 0x1080 <open@plt>`: a call to a small stub in the executable (`.plt`), which jumps through a GOT slot. `call qword ptr [rip + 0x8c39] # <__imp_CreateFileA>`: one instruction, an indirect call through the IAT slot named `__imp_CreateFileA` (the `__imp_` prefix is the linker's name for the slot, and it is how the object code of a Windows program refers to an imported function). The other two Windows calls, `call rbp` and `call r13`, are the same thing: the compiler loaded the IAT slots of `ReadFile` and `CloseHandle` into registers once, before the loop, and calls through the register. When you see `call reg` in Windows code, find where `reg` was loaded: if it was loaded from a `[rip + ...]` address inside `.idata`/`.rdata`, it is an import, and the IAT symbol names it.

```text
        ELF (dynamic, lazy binding)                    PE
   call open@plt                               call [__imp_CreateFileA]
      │                                           │
      ▼                                           ▼
   .plt stub:  jmp [GOT slot]                  IAT slot in the executable
      │                                           │  (filled before main runs)
      ▼                                           ▼
   .got.plt slot ─► at first: the dynamic      the loader read the import directory
      │              linker looks "open" up       (a name or an ordinal), found the name in
      ▼              in libc.so.6's .dynsym       KERNEL32.dll's export table, and wrote
   libc.so.6: open                                the address into the slot
                                               KERNEL32.dll: CreateFileA
```

The same idea, with three differences that matter when reading: in ELF the executable names the **functions** (symbol names, matched in *any* needed library according to the search order, which is why one ELF function can be provided by a different library later: `LD_PRELOAD`), while in PE every import names its **DLL** as well as the function, and the function can be imported **by ordinal** (a number) instead of a name; this ELF binds **lazily** (its seven imported functions have `JUMP_SLOT` relocations and its dynamic section has no `BIND_NOW` flag: each GOT slot first points back into the PLT, and the dynamic linker resolves the name at the first call; the build flag `-z now` turns that off); PE imports are resolved before the program starts (for ordinary imports; delay-loaded imports are resolved on first call: from documentation, not run here). The mechanisms (Chapter 17 of the book, linking and runtime resolution) are the same family.

## 23.7 Comparing equivalent functionality

The same function, `count_text`, in four builds. How different is the code?

<!-- run: python3 compare.py count_text plat_read_file main -->
```text
build                                 count_text  plat_read_file            main
out/linux/wcount-clang                        37              50              99
out/linux/wcount-gcc                          45              41              85
out/windows/wcount-clang.exe                  42              69             103
out/windows/wcount-gcc.exe                    46              56              77
```

<!-- expect: python3 compare.py count_text | awk 'NR==2 {print $2}' => 37 -->
<!-- expect: python3 compare.py count_text | awk 'NR==3 {print $2}' => 45 -->
<!-- expect: python3 compare.py count_text | awk 'NR==4 {print $2}' => 42 -->
<!-- expect: python3 compare.py count_text | awk 'NR==5 {print $2}' => 46 -->
<!-- expect: ./show.sh out/windows/wcount-clang.exe count_text | grep -c 0x1000193 => 1 -->
<!-- expect: ./show.sh out/linux/wcount-clang count_text | grep -o 0x811c9dc5 | sort -u => 0x811c9dc5 -->

The core function is 37 instructions with clang on Linux and 42 with clang on Windows, with gcc 45 and 46 (different compilers, different choices). The Windows version of the same compiler is five instructions longer. The listing shows where: the three pushes at its start (`push r14`, `push rsi`, `push rdi`, with the matching pops) and the clearing of the counters (Linux clears `lines` and `words` with one 16-byte `movups`, Windows with one 8-byte `mov qword ptr [r8], 0x0`, because they are 32-bit there), while the argument registers (`rcx`, `rdx`, `r8` instead of `rdi`, `rsi`, `rdx`) and the 32-bit fields account for most of the other changed lines. Apart from those the two are the same algorithm: a `movzx` of the byte, a jump table for the character classes, the multiplication by 16777619 for FNV. The line `h = (h ^ c) * 16777619u` compiles to the same `imul` with the constant `0x1000193`, an instruction sequence that is a recognizable signature of FNV-1a on either platform (the offset basis is `2166136261` = `0x811c9dc5`).

Comparing builds is a method, not just a curiosity: **a function you understood on one platform is a template for the other**. If an earlier build of the target (or a sibling product) is available for the other platform, a matching of functions by their constants and call structure (Chapter 11, function recovery) finds the correspondence, and the parts that differ are the platform layer.

## 23.8 Platform-specific implementation choices

What the source chose, and what the runtime chose for it, accumulate into behaviour that you can observe in a binary.

**Start-up.** Neither platform starts the program at `main`. On Linux the entry `_start` ends in a call through the GOT to `__libc_start_main`; on Windows the entry is `mainCRTStartup`, which records that this is a console application and calls the real start-up, which obtains the command line with `__getmainargs` before calling `main`:

<!-- run: objdump -d -M intel --disassemble=_start out/linux/wcount-clang | grep call | sed 's/^ *[0-9a-f]*:\s*[0-9a-f ]*\s//; s/  */ /g' -->
```text
call QWORD PTR [rip+0x2ee3] # 3fb8 <__libc_start_main@GLIBC_2.34>
```
<!-- run: ./show.sh out/windows/wcount-clang.exe mainCRTStartup | head -6 -->
```text
push	rbp
mov	rbp, rsp
sub	rsp, 0x20
mov	rax, qword ptr [rip + 0x7c51] # 0x140009080 <.refptr.__mingw_app_type>
mov	dword ptr [rax], 0x0
call	0x140001010 <.text+0x10>
```

**The command line.** On Linux the kernel passes `argv` as an array of strings on the stack. On Windows the process receives **one string** (retrievable with `GetCommandLineA`/`GetCommandLineW`), and splitting it into arguments is the C runtime's job, done by the `__getmainargs` call above, with Microsoft's own quoting rules. A Windows program that does not use the C runtime has to do that parsing itself (`CommandLineToArgvW`, as `badge.exe` of Chapter 22 does).

**Line endings.** The Windows C runtime opens standard output in *text mode*, in which `\n` is written as `\r\n`. `wcount` prints with `printf` and a `\n`; with `-b` it first calls `plat_binary_stdout` (a no-op on Linux, `_setmode(_fileno(stdout), _O_BINARY)` on Windows). The last bytes of each output, under Wine:

<!-- run: ./out/linux/wcount-clang samples/sample.txt | tail -c 12 | od -c | head -2 -->
```text
0000000   u   m       c   b   a   d   3   b   b   8  \n
0000014
```
<!-- run: WINEDEBUG=-all wine out/windows/wcount-clang.exe samples/sample.txt | tail -c 12 | od -c | head -2 -->
```text
0000000   m       c   b   a   d   3   b   b   8  \r  \n
0000014
```
<!-- run: WINEDEBUG=-all wine out/windows/wcount-clang.exe -b samples/sample.txt | tail -c 12 | od -c | head -2 -->
```text
0000000   u   m       c   b   a   d   3   b   b   8  \n
0000014
```

`\r \n` at the end of the Windows output, and plain `\n` with `-b`: under Wine. On the real Windows 11 machine (*run on Windows 11 23H2 (10.0.22631)*; the redirected output of the two runs, as bytes) the report is one byte longer without `-b` and ends in `0d 0a`:

<!-- run: cat windows/lineend.txt -->
```text
o-text.bin: 61 bytes, last four: 62 38 0d 0a
o-bin.bin: 60 bytes, last four: 62 62 38 0a
```

(61 bytes against 60: the one line of the report.) Nothing in the *source* of `wcount.c`'s report mentions `\r`, and the program's own *code* does not add it: it is the C runtime's text mode (documented for the Microsoft runtime, and observed on Windows 11 and in Wine's `msvcrt`). A reverse engineer comparing the outputs, or looking for the string `"\n"` in the binary and not finding a `0d 0a`, must know that the translation happens in the library. The same is true on input; this chapter's challenge uses it.

**Types.** `long` and the structure layouts (section 23.4). **Paths:** Windows uses `\` and drive letters (the documentation says that many functions accept `/` as well: not tested here), Linux only `/`; a binary that builds paths shows `\\` in its strings or `/`, and the choice tells you which platform's idioms the author had in mind. **Strings:** the Windows API has `A` (ANSI code page) and `W` (UTF-16) versions of every function that takes text (`CreateFileA` here), and many programs use `W`; Linux uses bytes, normally UTF-8.

## 23.9 Portability at the binary level

A binary is not portable across operating systems: an ELF does not run on Windows and a PE does not run on Linux. What is portable:

| What | Across platforms | Evidence in this chapter |
|---|---|---|
| The **source** of the core | yes, if it avoids platform types and calls | `count_text` is the same C; the results agree (23.1) |
| The **algorithm**, constants, formats | yes, they show up in both binaries | FNV-1a's constants (23.7) |
| The data **layouts** | **no**, when types differ | `long` and `struct stats` (23.4) |
| The **calling convention** | no | `rdi`/`rcx` (23.4) |
| The **system interface** | no | `open` vs `CreateFileA` (23.5) |
| The **output bytes** | not even with the same source | `\r\n` (23.8) |

Two *compatibility layers* run the other platform's binaries: **Wine** runs PE programs on Linux, and everything in this chapter that "ran on Windows" ran on it; and **WSL** (the Windows Subsystem for Linux), which runs ELF programs on Windows: WSL 1 translated system calls, WSL 2 runs a real Linux kernel in a lightweight virtual machine (this is from Microsoft's documentation and not something I could run). The compatibility layer is why [Appendix A](../../../book_001/appendices/A-linux-wsl-setup.md) can ask a Windows reader to run Linux tools: a Linux ELF is exactly what runs inside WSL. For a reverse engineer, a layer is a place to observe: Wine's `+loaddll`, `+relay` traces, or `strace` on the Wine process show how the Windows program's calls land on Linux.

**The seam.** In a program that supports both platforms the OS-specific code is a small layer. Find it in an unknown build, and you know which functions are the program's logic (portable, identical on both platforms) and which are glue. Here: the functions whose code calls an imported OS function, which in the unstripped binaries are `plat_read_file`, `plat_name`, `plat_binary_stdout` and `main`, and in a stripped one are the functions near the import calls (Exercise 4).

## 23.10 Guided exercises

Build first: `make`. `check_ch23.py` in `exercises/solutions/ch23/` re-derives every answer.

1. **Fill in the table.** For `wcount-clang` and `wcount-clang.exe`, fill in: file size, entry point, preferred or random base, number of sections, names of the section that holds the code and the section that holds the strings, the library names the program imports, and the number of imported functions.
2. **A nine-argument call.** Write `sum9` (nine `int64_t` arguments) in a file of your own, compile it for both targets with the flags of the Makefile, and say, before looking, where the seventh to ninth arguments are read in each. Then check.
3. **Missing and unreadable.** Run both builds on a file that does not exist and on a directory. Compare the messages, the exit statuses and, for the Linux build, the system call that fails (with its `errno`). What does the Windows platform layer do in each case, and what does the shared core do?
4. **Find the seam.** For `out/windows/wcount-clang.exe` list every function of the program (not the runtime's) that calls an imported function, using Ghidra (`../../tools/ghidra.sh BINARY functions` and `decompile NAME`), and for `out/linux/wcount-clang` the same with `objdump`. Which functions are the platform layer?
5. **Compiler or platform?** Compare `count_text` in the four builds (`compare.py`). For each difference you find between `wcount-clang` and `wcount-gcc` on the same platform, and each between Linux and Windows with the same compiler, say whether it is the compiler's choice or the platform's, and how you know.
6. **Prove the line endings.** Write a test (shell or Python) that runs both builds on `samples/sample.txt` and fails if the Linux output contains a `\r` or the Windows output (without `-b`) does not, then show that `-b` makes the outputs byte-identical apart from the platform name.

## 23.11 Independent challenge

`out/linux/tally` and `out/windows/tally.exe` are stripped builds of one program (the source is `samples/tally.c`, the answer key). The program reads standard input and prints how many bytes it received and their sum. Without opening the source, run both on the same inputs and **find an input on which they disagree**; then explain, from the binaries, why, and say which build is "right". Write the investigation report ([Chapter 6](../06-working-in-ghidra/README.md)): the input, the two outputs, the cause, and the evidence from the Windows binary. The Windows transcript `windows/tally.txt` shows what the real Windows 11 machine prints for three inputs, but find your own input first. Hint: what does the Windows binary import that the Linux binary has no counterpart for, and what does the C library do between the operating system and the program?

## 23.12 Documentation exercise

In Microsoft's "x64 calling convention" documentation, find the rule for a **return value larger than 8 bytes** and the rule for structures passed by value; in the System V AMD64 ABI document (the "classification" algorithm of section 3.2.3), find the rule for a 16-byte struct. Verify each rule on `make_pair` and `take_triple` of `abi.c`, and state one case in which the documents say the System V rule would pass a 16-byte struct on the stack instead of in registers (try one in clang and check it).

## 23.13 Summary

- A fair comparison uses **one compiler** for both platforms: then the differences are the platform's. Different compilers add differences of their own.
- ELF and PE hold the same kinds of information (header, code, constants, data, imports, relocations, exception data); the names and the loader's map differ. Size differences usually come from how the C runtime is linked.
- The **calling conventions** differ in registers, shadow space, the red zone, callee-saved registers and by-value structures. Hidden first arguments, `[rsp + 0x28]` and pushes of `rsi` and `rdi` are Microsoft x64 markers.
- `long` is 64 bits on Linux and 32 on Windows: data layouts change with the platform.
- Linux programs reach the kernel through a stable system call interface; Windows programs go through the Win32 API and `ntdll`, whose lowest numbers are not stable.
- The libraries are reached through the PLT/GOT on Linux and the IAT on Windows; the loader fills both.
- The C runtime changes what a program does (line endings, argument parsing) in ways that the program's own code does not show.
- Binaries are not portable across operating systems; source, algorithms and formats are. Find the seam.

## 23.14 What to carry forward

- The idea that a function in one build is a **template** for the same function in the other.
- Part V: Chapter 24 (file formats) and Chapter 25 (protocols) meet the layout and text-mode differences again, in data that crosses platforms. Chapter 27's difficult samples include programs that resolve their imports themselves, which turns the comparison of section 23.6 into a recovery problem.
- Part VI (clean-room): a behavioural specification (Chapter 30) must state which platform behaviours are part of the specified behaviour and which belong to the runtime.
