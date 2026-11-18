# Resources: where to look things up

Every chapter points to authoritative sources the **first time** it uses something new (a system call, an instruction, a directive, a debugger command). This page collects them. Prefer these primary sources over blog posts, and check the version: tools change.

*Links were checked on 2026-11-04 (HTTP 200) unless marked ⚠. Sites marked ⚠ answered automated checks with 403, which usually means they block scripts, not that the page is gone; open them in a browser.*

## On your own machine (always matches your installed versions)

| What | How |
|---|---|
| Linux system calls and C library | `man 2 write`, `man 2 read`, `man 2 syscall` (register conventions), `man 2 _exit` |
| System call numbers | `grep -w __NR_write /usr/include/x86_64-linux-gnu/asm/unistd_64.h` |
| ASCII table | `man 7 ascii` |
| ELF format | `man 5 elf` |
| Tools | `llvm-mc --help`, `man ld`, `man objdump`, `man readelf`, `man gdb`, `info make` |
| Search manuals by keyword | `man -k keyword` (also `apropos keyword`) |

`man 2 NAME` means "section 2 (system calls), page NAME". Sections: 1 commands, 2 system calls, 3 C library, 5 file formats, 7 overviews.

## Linux

- [Linux man-pages online](https://man7.org/linux/man-pages/): [write(2)](https://man7.org/linux/man-pages/man2/write.2.html), [read(2)](https://man7.org/linux/man-pages/man2/read.2.html), [_exit(2)](https://man7.org/linux/man-pages/man2/exit.2.html), [syscall(2)](https://man7.org/linux/man-pages/man2/syscall.2.html), [ascii(7)](https://man7.org/linux/man-pages/man7/ascii.7.html), [elf(5)](https://man7.org/linux/man-pages/man5/elf.5.html)
- [x86-64 system call table (Linux source)](https://github.com/torvalds/linux/blob/master/arch/x86/entry/syscalls/syscall_64.tbl): number → name → kernel entry point

## LLVM and the GNU assembler (the assembler)

- [llvm-mc command guide](https://llvm.org/docs/CommandGuide/llvm-mc.html), [llvm-objdump](https://llvm.org/docs/CommandGuide/llvm-objdump.html), [llvm-objcopy](https://llvm.org/docs/CommandGuide/llvm-objcopy.html), [llvm-nm](https://llvm.org/docs/CommandGuide/llvm-nm.html)
- [GNU assembler manual](https://sourceware.org/binutils/docs/as/) (the directives `llvm-mc` shares)
  - [Pseudo-Ops](https://sourceware.org/binutils/docs/as/Pseudo-Ops.html), [i386-Syntax](https://sourceware.org/binutils/docs/as/i386_002dSyntax.html), [Symbol Names (local labels)](https://sourceware.org/binutils/docs/as/Symbol-Names.html)
  - [`.ascii`](https://sourceware.org/binutils/docs/as/Ascii.html), [`.byte`](https://sourceware.org/binutils/docs/as/Byte.html), [`.equ`](https://sourceware.org/binutils/docs/as/Equ.html), [`.fill`](https://sourceware.org/binutils/docs/as/Fill.html), [`.skip`](https://sourceware.org/binutils/docs/as/Skip.html), [`.macro`](https://sourceware.org/binutils/docs/as/Macro.html), [`.include`](https://sourceware.org/binutils/docs/as/Include.html), [`.globl`](https://sourceware.org/binutils/docs/as/Global.html)
- [NASM manual](https://www.nasm.us/doc/) (for reading NASM tutorials; Appendix B §B.10 converts its syntax)

## The x86-64 instruction set

- **Authoritative:** [Intel® 64 and IA-32 Architectures Software Developer's Manual (combined volumes, PDF)](https://cdrdv2.intel.com/v1/dl/getContent/671200), and Intel's [SDM landing page](https://www.intel.com/content/www/us/en/developer/articles/technical/intel-sdm.html) ⚠ for the current edition. Volume 1 describes registers, flags, and data types (§3.4.1 General-Purpose Registers, §3.4.3 EFLAGS Register, §4.2.1 Integers, §1.3.1 Bit and Byte Order). **Volume 2** is the instruction-set reference, with one entry per instruction, titled like *DIV—Unsigned Divide*: a *Description*, *Operation* pseudocode, and *Flags Affected*. The PDF is large; search for the entry title. (AMD publishes an equivalent manual.)
- Third-party web copies of the Intel entries exist and can be easier to browse, but **book chapters cite Intel's manual**, not copies. See the citation policy below.

## Citation policy

1. **Official documentation must be cited when it exists** (manual pages, the LLVM, LLDB, and GDB manuals, Intel and AMD manuals, the System V ABI, kernel sources, Microsoft documentation). Never cite a blog or mirror *instead of* an official source for the same claim.
2. **Blogs, tutorials, and talks are fine when no official documentation covers the point** (for example, an explanation of a teaching technique, or a tool quirk the manuals leave out). Label them as such and say what they add.
3. Cite the source that actually contains the claim, and verify it. (Example: `man 2 syscall` does not say the kernel destroys `rcx` and `r11`; the System V ABI, Appendix A.2.1, and Intel's *SYSCALL* entry do.)
4. Run `make check-links` before publishing a chapter.

## Calling conventions (used from Chapter 9 on)

- [System V Intel386 ABI, version 1.1 (32-bit)](https://github.com/hjl-tools/x86-psABI/wiki/intel386-psABI-1.1.pdf): §2.2 *Function Calling Sequence*, Table 2.3 *Register Usage*. The 32-bit Linux system call numbers: [`syscall_32.tbl`](https://github.com/torvalds/linux/blob/master/arch/x86/entry/syscalls/syscall_32.tbl) (Appendix C §C.8)
- [System V AMD64 psABI](https://gitlab.com/x86-psabi/x86-64-abi) ⚠: the official repository. Appendix A.2.1 covers the Linux kernel calling convention (item 2: the kernel destroys `%rcx` and `%r11` on `syscall`).

## Debugger and binary tools

- [GDB manual](https://sourceware.org/gdb/current/onlinedocs/gdb.html): [Starting](https://sourceware.org/gdb/current/onlinedocs/gdb.html/Starting.html), [Breakpoints](https://sourceware.org/gdb/current/onlinedocs/gdb.html/Set-Breaks.html), [Continuing and Stepping](https://sourceware.org/gdb/current/onlinedocs/gdb.html/Continuing-and-Stepping.html), [Registers](https://sourceware.org/gdb/current/onlinedocs/gdb.html/Registers.html), [Examining Memory](https://sourceware.org/gdb/current/onlinedocs/gdb.html/Memory.html), [Output Formats](https://sourceware.org/gdb/current/onlinedocs/gdb.html/Output-Formats.html)
- **strace:** [strace.io](https://strace.io/) and `man 1 strace`; **ltrace:** `man 1 ltrace` (Appendix E §E.6)
- [GNU Binutils](https://sourceware.org/binutils/docs/binutils/): [objdump](https://sourceware.org/binutils/docs/binutils/objdump.html), [readelf](https://sourceware.org/binutils/docs/binutils/readelf.html)
- [GNU Make manual](https://www.gnu.org/software/make/manual/) ⚠

## Windows and WSL

- Microsoft Learn, official: [Install WSL](https://learn.microsoft.com/en-us/windows/wsl/install), [Basic commands](https://learn.microsoft.com/en-us/windows/wsl/basic-commands), [Set up a development environment](https://learn.microsoft.com/en-us/windows/wsl/setup/environment), [File systems](https://learn.microsoft.com/en-us/windows/wsl/filesystems), [Troubleshooting](https://learn.microsoft.com/en-us/windows/wsl/troubleshooting), [Compare WSL versions](https://learn.microsoft.com/en-us/windows/wsl/compare-versions)
- Visual Studio Code, official: [Developing in WSL](https://code.visualstudio.com/docs/remote/wsl)
- Setup walk-through with troubleshooting: [Appendix A](../book_001/appendices/A-linux-wsl-setup.md)

## C toolchains on Windows (Chapter 25, optional)

- **MSYS2:** [msys2.org](https://www.msys2.org/), [environments](https://www.msys2.org/docs/environments/) (the docs say to choose `UCRT64` if unsure; `CLANG64` uses LLVM), [installer](https://www.msys2.org/docs/installer/), [package search](https://packages.msys2.org/)
- **LLVM/Clang:** [Getting started with Clang](https://clang.llvm.org/get_started.html), [LLVM releases (GitHub)](https://github.com/llvm/llvm-project/releases), [LLVM project](https://llvm.org/)
- **MinGW-w64:** [mingw-w64.org](https://www.mingw-w64.org/)

## Virtual machines (non-Windows readers)

- **VirtualBox:** [Downloads](https://www.virtualbox.org/wiki/Downloads), [User Manual](https://www.virtualbox.org/manual/UserManual.html) (see *Known Limitations*: on Apple Silicon hosts "x86-based guest operating systems will not run")
- **Ubuntu:** [Download](https://ubuntu.com/download), [Run Ubuntu Desktop on a VM using VirtualBox](https://ubuntu.com/tutorials/how-to-run-ubuntu-desktop-on-a-virtual-machine-using-virtualbox)
- **UTM / QEMU:** [UTM](https://mac.getutm.app/), [UTM documentation](https://docs.getutm.app/) (see [Settings (QEMU): System](https://docs.getutm.app/settings-qemu/system/)), [QEMU system emulation](https://www.qemu.org/docs/master/system/index.html)

## Firmware, microcontrollers and RISC-V (Chapters 27 to 30)

- **UEFI:** [UEFI specifications](https://uefi.org/specifications) (the System Table, Boot Services, Runtime Services, protocols, the calling convention for x86-64); [EDK II](https://github.com/tianocore/edk2) (the reference implementation, and what OVMF is built from).
- **AVR / Arduino Uno R3:** the [ATmega328P datasheet](https://ww1.microchip.com/downloads/en/DeviceDoc/ATmega48A-PA-88A-PA-168A-PA-328-P-DS-DS40002061A.pdf) (register summary, memory map, timers, USART, interrupt vectors); the [AVR Instruction Set Manual](https://ww1.microchip.com/downloads/en/DeviceDoc/AVR-InstructionSet-Manual-DS40002198.pdf); the [Arduino Uno Rev3 page](https://docs.arduino.cc/hardware/uno-rev3/); [avrdude](https://avrdudes.github.io/avrdude/) (uploading); [simavr](https://github.com/buserror/simavr) (the simulator the Chapter 29 tests use).
- **RISC-V:** the [specifications](https://riscv.org/technical/specifications/) (unprivileged and privileged ISA); the [psABI calling convention](https://github.com/riscv-non-isa/riscv-elf-psabi-doc/blob/master/riscv-cc.adoc); the [SBI specification](https://github.com/riscv-non-isa/riscv-sbi-doc); the [assembly programmer's manual](https://github.com/riscv-non-isa/riscv-asm-manual); [QEMU's `virt` machine](https://www.qemu.org/docs/master/system/riscv/virt.html); [LLVM RISC-V usage](https://llvm.org/docs/RISCVUsage.html).
- **Other architectures (Chapter 31):** the [Arm Architecture Reference Manual (A-profile)](https://developer.arm.com/documentation/ddi0487/latest); [AAPCS64](https://github.com/ARM-software/abi-aa/blob/main/aapcs64/aapcs64.rst) (the 64-bit Arm calling convention).

## Other languages (Transfer sections)

- [Rust: install](https://www.rust-lang.org/tools/install), [The Rust Reference](https://doc.rust-lang.org/reference/) (type layout, `extern` blocks, the `no_mangle` attribute)
- [Zig: download](https://ziglang.org/download/), [Zig documentation](https://ziglang.org/documentation/master/)
- [GCC manual](https://gcc.gnu.org/onlinedocs/gcc/) (for example `-fwrapv` in Code Generation Options)
- The checks themselves: [`reference/language-checks/`](language-checks/README.md)

## A large third-party collection of papers and manuals

[tpn/pdfs](https://github.com/tpn/pdfs) (searchable at <https://tpn.github.io/pdfs>) is a community-kept collection of technical PDFs: processor manuals (several older revisions of Intel's and AMD's), papers on compilers, memory models, hashing, allocators and operating systems, conference slides. It is a convenience, not an authority: the files are copies of other people's documents, the revisions are often years old, and nothing there is checked against the publisher. For a fact you will cite, take the vendor's own document (see the list above and `reference/manuals/MANIFEST.md`); use the collection to find a paper by title when the original link has died.

Three more collections of programming books, all of the same kind (copies of books gathered by their maintainers, not checked against the publishers, so check a book's licence and edition before relying on a copy): [VadymMakohon/eBook](https://github.com/VadymMakohon/eBook) (a curated selection of programming eBooks by language), [dan-savage/Coding-Books](https://github.com/dan-savage/Coding-Books) (general coding reference books) and [avinash201199/Free-programming-books](https://github.com/avinash201199/Free-programming-books) (free programming books as PDFs). They are useful for the general-programming books these three books do not try to replace (algorithms, language tutorials); for the architecture and operating-system documents the books cite, use the vendor copies.

## Habits for reading a reference

1. Start from the **question** ("what does `div` put in `edx`?"), not from page one.
2. Find the exact entry; read *Description*, then *Operation* and *Flags Affected*.
3. Check the **version/edition** and architecture (x86-64 vs 32-bit pages differ).
4. Confirm with a tiny experiment in GDB. Documentation and reality occasionally disagree, and a quick test settles it.
