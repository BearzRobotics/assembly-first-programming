# Chapter 4, documentation exercise

1. **`LEA` and the flags.** The Intel manual's `LEA` entry (volume 2) lists "Flags Affected: None". The experiment (`doc1-lea-flags.asm`) sets the carry
   flag with `stc`, runs `lea eax,[rdi+rdi*4]` and reads the carry flag back with `setc`: the exit status is **1**, the flag survived. The contrast
   (`doc1b-add-flags.asm`): after an `add 1, 1` the flag is 0 (exit status 0).
2. **`ENDBR64`.** Encoding `f3 0f 1e fa` (`llvm-mc --show-encoding` prints `# encoding: [0xf3,0x0f,0x1e,0xfa]`). Where indirect-branch tracking is not enforced it
   executes as a no-operation: on this machine (a Ryzen 7600X, which I believe does not enforce it; every default build of the chapter runs here) the
   `endbr64` at the start of each function does nothing, which is why a distribution can put it in every binary. I did not read the opcode-map wording of the manual to check
   *why* it is a no-op on older processors.
3. **The red zone and `al`.** The System V ABI's rule: the 128 bytes below `rsp` may be used by a function without moving `rsp`, and a
   call to a variadic function needs `al` to hold an upper bound on the vector registers used. `max3` (a leaf function with no `sub rsp`) relies on the
   first; the `mov eax,0x0` before each `call printf` in `main` relies on the second.
