# Chapter 31, exercise 1 - the six questions for 32-bit x86 Linux

Sources: Chapter 2's `hello32.asm`, Appendix C, `man 2 syscall`.

1. **Unit of execution and start.** A process, started from a 32-bit ELF file (`ld -m elf_i386`); the entry point is `_start`.
2. **Registers.** Eight general-purpose registers of 32 bits (`eax`, `ebx`, `ecx`, `edx`, `esi`, `edi`, `ebp`, `esp`); `eflags`; no `r8`-`r15`.
3. **Memory.** A virtual address space, 4 GiB at most (32-bit addresses); the program is loaded at `0x08048000` by `ld`'s default for `elf_i386`.
4. **I/O and exit.** The software interrupt `int 0x80`: the system call number goes in `eax` (`write` = 4, `exit` = 1), arguments in `ebx`, `ecx`, `edx`.
5. **Calling convention.** *cdecl*: arguments are pushed on the **stack** (right to left), the result is in `eax`; `eax`, `ecx`, `edx` are the caller's (the callee may change them), `ebx`, `esi`, `edi`, `ebp` are the callee's to preserve (Appendix C §C.8).
6. **Tools.** `llvm-mc -triple=i386-linux-gnu`, `ld -m elf_i386`, `lldb`; the manual is the System V i386 psABI.

The check: assembling `hello32.asm` gives the two-byte system call instruction `cd 80` (`int 0x80`), where the 64-bit programs have `0f 05` (`syscall`). `check_ch31.py` repeats it.
