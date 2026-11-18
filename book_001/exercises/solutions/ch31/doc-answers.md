# Chapter 31, documentation exercise - answers

1. **`ADD (shifted register)`** (Arm ARM): `imm6` is the **shift amount** applied to the second source register `Rm` before the add;
   `shift` chooses the kind: `00` LSL, `01` LSR, `10` ASR, `11` reserved (the encoding is unallocated: the assembler has no
   mnemonic for it). For `add w0, w1, w2, lsl #3` `llvm-mc --show-encoding` prints `[0x20,0x0c,0x02,0x0b]`, the word
   `0x0b020c20`: `sf=0`, `shift=00`, `Rm=2`, `imm6=3` (`000011`), `Rn=1`, `Rd=0`. `ex2-decode.py 0x0b020c20` agrees (`check_ch31.py` runs both).
2. **`ADDW`** (RISC-V unprivileged ISA, RV64I): it adds the low 32 bits of the two registers and **sign-extends the 32-bit result to 64
   bits** (manual: not testable here without a RISC-V run). That is why RV32 has no `ADDW`: its registers already are 32 bits wide (exercise 3).
3. **MIPS errors** (`man 2 syscall`, the `mips` row and note [1]): `a3` is the error flag (0 for no error); the value in `v0` is the
   error number, **positive**, when `a3` is set. On x86-64 (no error register) the kernel returns a negative error number in `rax`
   (`-errno`): the convention of every system call in Chapters 2 to 21.
