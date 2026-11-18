# Solution — 09-unbalanced-stack  (SPOILER)

**Symptom:** `hi` is printed, then `Segmentation fault` (exit status 139).

**Root cause:** `greet` starts with `push rax` and never pops it. When `ret` runs, it takes whatever is at the top of the stack and jumps there. The top of the stack is no longer the return address; it is the saved `rax`, the number 5. So the CPU tries to continue at address `0x5`, which is not mapped, and the kernel kills the program.

In LLDB: `run` stops with `stop reason = signal SIGSEGV: address not mapped to object (fault address=0x5)` and `frame #0: 0x0000000000000005`. `register read rip` is `0x5` (the value that was pushed), and trying to disassemble there fails because nothing is mapped at that address. (GDB reports `Program received signal SIGSEGV ... 0x0000000000000005 in ?? ()`.)

**Fix:** every `push` needs a matching `pop` on every path before `ret` (here, `pop rax` before `ret`), or remove the unneeded `push`. `fixed.asm` does the latter (`rax` was not worth saving).

**Lesson:** `ret` trusts the stack. When a crash lands at a strange small address, suspect an unbalanced stack. Compare `rsp` before the `call` with `rsp` right before the `ret`; they must differ by exactly the return address that `call` pushed.
