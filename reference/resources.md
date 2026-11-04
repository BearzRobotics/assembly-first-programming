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
| Tools | `man nasm`, `man ld`, `man objdump`, `man readelf`, `man gdb`, `info make` |
| Search manuals by keyword | `man -k keyword` (also `apropos keyword`) |

`man 2 NAME` means "section 2 (system calls), page NAME". Sections: 1 commands, 2 system calls, 3 C library, 5 file formats, 7 overviews.

## Linux

- [Linux man-pages online](https://man7.org/linux/man-pages/): [write(2)](https://man7.org/linux/man-pages/man2/write.2.html), [read(2)](https://man7.org/linux/man-pages/man2/read.2.html), [_exit(2)](https://man7.org/linux/man-pages/man2/exit.2.html), [syscall(2)](https://man7.org/linux/man-pages/man2/syscall.2.html), [ascii(7)](https://man7.org/linux/man-pages/man7/ascii.7.html), [elf(5)](https://man7.org/linux/man-pages/man5/elf.5.html)
- [x86-64 system call table (Linux source)](https://github.com/torvalds/linux/blob/master/arch/x86/entry/syscalls/syscall_64.tbl): number → name → kernel entry point

## NASM (the assembler)

- [NASM manual](https://www.nasm.us/doc/)
  - [Layout of a source line (3.1)](https://www.nasm.us/doc/nasm03.html#section-3.1)
  - [`DB` and friends: initialized data (3.2.1)](https://www.nasm.us/doc/nasm03.html#section-3.2.1)
  - [`RESB` and friends: uninitialized data (3.2.2)](https://www.nasm.us/doc/nasm03.html#section-3.2.2)
  - [`EQU` (3.2.4)](https://www.nasm.us/doc/nasm03.html#section-3.2.4)
  - [Effective addresses (3.3)](https://www.nasm.us/doc/nasm03.html#section-3.3)
  - [Character strings and constants (3.4.2, 3.4.3)](https://www.nasm.us/doc/nasm03.html#section-3.4.2)
  - [Local labels (3.9)](https://www.nasm.us/doc/nasm03.html#section-3.9)
  - [Multi-line macros, `%macro` (5.6)](https://www.nasm.us/doc/nasm05.html#section-5.6)
  - [`DEFAULT` (8.2)](https://www.nasm.us/doc/nasm08.html#section-8.2), [`SECTION` (8.3)](https://www.nasm.us/doc/nasm08.html#section-8.3), [`GLOBAL` (8.7)](https://www.nasm.us/doc/nasm08.html#section-8.7)

## The x86-64 instruction set

- **Authoritative:** [Intel® 64 and IA-32 Architectures Software Developer's Manual](https://www.intel.com/content/www/us/en/developer/articles/technical/intel-sdm.html) ⚠. Volume 1 describes registers, flags, and data types; **Volume 2** is the instruction-set reference (one entry per instruction, with *Operation* pseudocode and *Flags Affected*). Section numbers can shift between editions, so search by title. (AMD publishes an equivalent manual.)
- **Convenient lookup (unofficial):** [felixcloutier.com/x86](https://www.felixcloutier.com/x86/) reproduces the Volume 2 entries as web pages with one page per instruction, e.g. [mov](https://www.felixcloutier.com/x86/mov), [movzx](https://www.felixcloutier.com/x86/movzx), [add](https://www.felixcloutier.com/x86/add), [sub](https://www.felixcloutier.com/x86/sub), [imul](https://www.felixcloutier.com/x86/imul), [div](https://www.felixcloutier.com/x86/div), [cmp](https://www.felixcloutier.com/x86/cmp), [Jcc](https://www.felixcloutier.com/x86/jcc), [jmp](https://www.felixcloutier.com/x86/jmp), [test](https://www.felixcloutier.com/x86/test), [and](https://www.felixcloutier.com/x86/and), [or](https://www.felixcloutier.com/x86/or), [xor](https://www.felixcloutier.com/x86/xor), [not](https://www.felixcloutier.com/x86/not), [inc](https://www.felixcloutier.com/x86/inc), [dec](https://www.felixcloutier.com/x86/dec), [syscall](https://www.felixcloutier.com/x86/syscall). Handy, but if it ever disagrees with Intel's manual, Intel wins.

## Calling conventions (used from Chapter 9 on)

- [System V AMD64 psABI](https://gitlab.com/x86-psabi/x86-64-abi) ⚠: the official repository. Appendix A.2.1 covers the Linux kernel calling convention (item 2: the kernel destroys `%rcx` and `%r11` on `syscall`).

## Debugger and binary tools

- [GDB manual](https://sourceware.org/gdb/current/onlinedocs/gdb.html): [Starting](https://sourceware.org/gdb/current/onlinedocs/gdb.html/Starting.html), [Breakpoints](https://sourceware.org/gdb/current/onlinedocs/gdb.html/Set-Breaks.html), [Continuing and Stepping](https://sourceware.org/gdb/current/onlinedocs/gdb.html/Continuing-and-Stepping.html), [Registers](https://sourceware.org/gdb/current/onlinedocs/gdb.html/Registers.html), [Examining Memory](https://sourceware.org/gdb/current/onlinedocs/gdb.html/Memory.html), [Output Formats](https://sourceware.org/gdb/current/onlinedocs/gdb.html/Output-Formats.html)
- [GNU Binutils](https://sourceware.org/binutils/docs/binutils/): [objdump](https://sourceware.org/binutils/docs/binutils/objdump.html), [readelf](https://sourceware.org/binutils/docs/binutils/readelf.html)
- [GNU Make manual](https://www.gnu.org/software/make/manual/) ⚠

## Habits for reading a reference

1. Start from the **question** ("what does `div` put in `edx`?"), not from page one.
2. Find the exact entry; read *Description*, then *Operation* and *Flags Affected*.
3. Check the **version/edition** and architecture (x86-64 vs 32-bit pages differ).
4. Confirm with a tiny experiment in GDB. Documentation and reality occasionally disagree, and a quick test settles it.
