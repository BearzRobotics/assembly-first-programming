# Solution — 20-misaligned-printf  (SPOILER)

**Symptom:** `./average` crashes with `Segmentation fault` (exit status 139). When the output goes to a pipe or a file it prints *nothing*, even though the first `printf` ran. A C library buffers standard output fully when it is not a terminal, and a crash throws the buffer away. `stdbuf -o0 ./average` turns the buffering off and shows the line `Mira: 6 scores`: the first call worked, and the second one crashed.

**Diagnosis:**

```console
$ lldb -b -s crash.lldb ./average          # run; then: disassemble -c 3 -s $pc; bt 3
* thread #1, stop reason = signal SIGSEGV: sent by kernel (SI_KERNEL)
    frame #0: libc.so.6`__printf(format="average ability score: %.2f\n")
->  0x7ffff7c640b9 <+57>: movaps %xmm0, -0x80(%rbp)
    frame #1: average`main at average.asm:24
```

The program stopped *inside libc*, on a `movaps`. That instruction copies 16 bytes and requires its memory operand to be at an address that is a multiple of 16; otherwise the processor raises a fault, which Linux reports as SIGSEGV with `SI_KERNEL` (the kernel, not a bad address, sent it). `printf` saves the vector registers with `movaps` only when `al` says there are floating-point arguments, which is why the first call (with `al = 0`) survived and the second (`al = 1`) did not.

**Root cause:** the System V ABI promises the callee that `rsp` is a multiple of 16 *just before* the `call` instruction (so it is 8 mod 16 once `call` has pushed the return address). `main` was entered with `rsp` ≡ 8 (mod 16), pushed nothing, and called `printf` with `rsp` still ≡ 8: the stack was misaligned by 8. The first call "worked" only because that path of `printf` never needed the alignment.

**Fix:** make `rsp` a multiple of 16 before each call. `sub rsp, 8` at the top of `main` and `add rsp, 8` before `ret` does it (a `push rbp` / `pop rbp` pair would too). See `solutions/20-misaligned-printf/average.asm`.

**Lesson:** the alignment rule is checked only some of the time. Code that violates it can pass every test until the day it calls a function that uses `movaps`. Count the bytes below the return address every time you write a function that makes calls: return address 8, each `push` 8, each `sub rsp, n` n.
