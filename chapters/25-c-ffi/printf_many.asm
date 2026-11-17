# printf_many.asm: more than six integer arguments. The first six go in registers; the rest go on the STACK, pushed
# from the last argument to the first, so the seventh argument ends up at the lowest address, [rsp] at the moment of the call.
.intel_syntax noprefix

.section .rodata
fmt: .asciz "%d %d %d %d %d %d %d\n"

.text
.globl main
main:
    push  rbp
    mov   rbp, rsp                  # rsp is now a multiple of 16
    lea   rdi, [rip + fmt]          # argument 1: the format
    mov   esi, 1                    # argument 2: the first %d
    mov   edx, 2                    # 3
    mov   ecx, 3                    # 4
    mov   r8d, 4                    # 5
    mov   r9d, 5                    # 6: the last argument that fits in a register
    push  7                         # argument 8 (the seventh %d) first...
    push  6                         # ...then argument 7: two pushes = 16 bytes, so rsp is STILL a multiple of 16
    xor   eax, eax
    call  printf@PLT
    add   rsp, 16                   # the caller removes the stack arguments again
    xor   eax, eax
    pop   rbp
    ret
