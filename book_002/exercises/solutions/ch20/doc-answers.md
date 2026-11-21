# Chapter 20, documentation exercise

1. `man winedbg`: `--no-start`: "Don't launch gdb directly; instead, print the target remote GDB command to execute and listen for connection from any GDB-compatible debugger." `wgdb.sh` reads that line and connects.
2. Microsoft's x64 calling convention: the caller reserves 32 bytes of shadow space (home space for `rcx`, `rdx`, `r8`, `r9`) and passes the first four integer or pointer arguments in those registers; further arguments go above the shadow space. Confirmed: the fifth argument of `WriteFile` is at `rsp+0x20` at the `call` and `rsp+0x28` after it (`gdb/s3-api.gdb`, `transcripts/windows-writefile.txt`), and the prologue of `triple` spills `ecx` to `0x10(%rbp)`, in the caller's home space.
3. GDB manual, "Signals": `handle SIGSEGV nopass` stops the signal from being passed to the program; `nostop` would not stop at it. Confirmed with `gdb/s7-swallow.gdb` (the program never sees the exception).
