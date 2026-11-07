# Solution — 20-clobbered-rbx  (SPOILER)

**Symptom:** the first line is right (`scores above  5: 6`), then the program dies with `Segmentation fault` (exit status 139).

**Diagnosis:** the crash is inside the assembly function, but the assembly function is not the only suspect:

```console
$ lldb -b -s crash.lldb ./report           # run; then: bt 2; disassemble -c 2 -s $pc; register read rbx
* thread #1, stop reason = signal SIGSEGV: address not mapped to object (fault address=0x7)
    frame #0: report`count_above at count.asm:13
->  cmp   [rdi + rbx*4], edx
    frame #1: report`main at main.c:11:50
```

The fault address is `0x7`, not a plausible array address, and `rdi` (the array) should hold an address. The second call to `count_above` was made by `main`, so look at how `main` was compiled (`objdump -d -M intel report`): the C compiler (at `-O2`) kept the address of the `scores` array in `rbx` for all three calls (`mov rbx, rsp` before the first call, then `mov rdi, rbx` before each call). But `count_above` had left `rbx` holding **7**, the loop's final index, so the second call passed 7 as the array.

**Root cause:** `rbx` is **callee-saved** (Chapter 9). `count_above` used it as its loop index without saving it first and restoring it before `ret`. A caller is entitled to expect `rbx`, `rbp`, and `r12`–`r15` to come back unchanged, and a C compiler relies on that heavily. Nothing in the assembly function misbehaves by itself; the damage is done to its caller, which is why the failure appears one call later, in a different place.

**Fix:** `push rbx` at the start, `pop rbx` before `ret` (see `solutions/20-clobbered-rbx/count.asm`). Or avoid the problem by using only caller-saved registers: `rcx` would have done for the index.

**Lesson:** a function that breaks the convention can still pass its own tests, if the test calls it from assembly that never relied on the registers it destroyed. The C compiler at `-O0` often keeps variables on the stack and would not have noticed. Test assembly functions with a caller that uses callee-saved registers, and see Chapter 20 for a program that checks it.
