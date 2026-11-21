# Chapter 13, exercise 5 - the handler

In `main` (`0x401648`): `mov esi, 0x401293; mov edi, 0xa; call signal@plt`. A call to `signal(signum, handler)` has the signal number in `edi` and the handler in `esi`: **signal 10 (`SIGUSR1`), handler `0x401293`**. `ltrace -e signal` prints the same: `signal(SIGUSR1, 0x401293)`.

The handler is two instructions:

```
401293:  mov DWORD PTR [rip+0x2e47], edi      # 4040e0
401299:  ret
```

It stores its argument (the signal number the kernel passes in `edi`) into the global at **`0x4040e0`** (`got_signal` in the symbol build, a `volatile sig_atomic_t` in the source, in `.bss`), and returns. After `raise(SIGUSR1)` returns, `main` prints that global: `signal 10`. `check_ch13.py` resolves the address from the disassembly and compares it with the symbol build's `nm`.
