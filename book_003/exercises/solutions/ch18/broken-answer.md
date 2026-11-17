# The broken program — diagnosis

**Symptom:** the breakpoint handler runs (its message appears), and then a second exception, vector 13 (#GP, error code 0), is reported
at an address inside `isr_common`. QEMU's log (`-d int`) records it as `v=0d e=0000` (a fault) at `isr.isr_common+55`. In the disassembly that address is
the `iretq`: the instruction that *returns* from the exception is the one faulting.

**Cause:** the stub does not execute `addq $16, %rsp` before `iretq`. The two words the stubs pushed (vector number and error code) are
still on the stack, so `iretq` pops the vector (3) as `rip`, the error code (0) as `cs`, and what follows as `rflags`, `rsp` and `ss`.
Loading a null code selector is a general protection fault.

**How to find it without the diff:** (1) the log names the faulting instruction (an `iretq`); (2) an `iretq` can only fault if its operands are wrong; (3)
its operands are the five words at `rsp`, so print them in gdb at the breakpoint (`x/6gx $rsp`) and compare with the frame the
processor pushed: the first two words are small numbers (3 and 0), obviously not addresses. The fix is the missing instruction.

**The `cld` question:** the System V ABI says the direction flag is clear at every function call, and a handler can be entered with
it set (the interrupted program may have set it for a backwards copy). A compiled `memcpy` or `@memset` in a handler would then copy
*backwards*, silently corrupting memory. `isr_common` executes `cld` before calling Zig for exactly this reason.
