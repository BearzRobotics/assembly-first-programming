# misalign.asm: printf of a floating-point number with the stack aligned (PAD = 8) or not (PAD = 0).
# Entry to main has rsp = 8 (mod 16) because the call pushed the return address. Build:
#   llvm-mc ... --defsym PAD=8 -o ok.o misalign.asm        or        --defsym PAD=0 ...
.intel_syntax noprefix

.section .rodata
fmt: .asciz "%f\n"
val: .double 1.5

.text
.globl main
main:
    sub   rsp, PAD                  # PAD = 8 makes rsp a multiple of 16 at the call; PAD = 0 leaves it 8 off
    lea   rdi, [rip + fmt]
    movsd xmm0, [rip + val]
    mov   eax, 1                    # one vector register used
    call  printf@PLT
    add   rsp, PAD
    xor   eax, eax
    ret
