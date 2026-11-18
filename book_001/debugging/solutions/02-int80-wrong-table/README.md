# Solution — 02-int80-wrong-table  (SPOILER)

**Symptom:** the program prints nothing, and `echo $?` shows `0`, although the last lines of the program say `exit(3)`. No error, no crash.

**Root cause:** the program is a 64-bit program, but it calls the kernel with `int 0x80`. That instruction enters the kernel's **32-bit system call interface**, which has its **own table of numbers** and its own argument registers (`ebx`, `ecx`, `edx`, ...). In that table, number **1 is `exit`**, not `write` (64-bit table: `write` = 1, `exit` = 60). So the "write" call was really `exit(ebx)`. `ebx` was never set, so it held 0: the program ended immediately, with status 0, before it could print anything or reach its own `exit(3)`.

| | 64-bit (`syscall`) | 32-bit (`int 0x80`) |
|---|---|---|
| `write` | 1 | 4 |
| `exit` | 60 | 1 |
| argument registers | `rdi`, `rsi`, `rdx`, `r10`, `r8`, `r9` | `ebx`, `ecx`, `edx`, `esi`, `edi`, `ebp` |

How to see it: in LLDB, `process launch --stop-at-entry` and `si` until the `int 0x80` is the next line; one more `si` and LLDB reports `Process N exited with status = 0`: the program ended *at* that instruction. (GDB: `break _start`, `run`, `stepi`; it reports `[Inferior 1 (process N) exited normally]`.) A second clue is the exit status (0 instead of 3). To confirm, compare `grep -w __NR_write /usr/include/x86_64-linux-gnu/asm/unistd_64.h` with the same command on `unistd_32.h`.

**Fix:** use `syscall` with the 64-bit numbers (`fixed.asm`). (Or write the whole program for 32-bit Linux, as in `chapters/02-first-executable/hello32.asm`; never mix the two.)

**A second trap with the same cause:** in a 64-bit program, `int 0x80` uses only the low 32 bits of the registers, so a pointer such as a stack address (`0x7fffffffdba0`) is truncated and the call fails with `EFAULT` (`-14`). It worked above for `message` only because static data sits at a low address (`0x402000`).

**Lesson:** a system call is not just "the kernel", it is an interface with a specific table, registers, and word size. When code from an older tutorial uses `int 0x80`, it is written for 32-bit Linux. See Appendix C §C.8.
