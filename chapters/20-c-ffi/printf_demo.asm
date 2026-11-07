# printf_demo.asm: printf is VARIADIC. The caller must put in al an upper bound on the vector registers used.
.intel_syntax noprefix

.section .rodata
fmt_int:   .asciz "%s is level %d, with %ld experience points\n"
fmt_dbl:   .asciz "average ability score: %.2f\n"
name:      .asciz "Mira"
avg:       .double 12.5                 # an 8-byte floating-point constant

.text
.globl main
main:
    push  rbp
    mov   rbp, rsp
    lea   rdi, [rip + fmt_int]          # 1st argument: the format
    lea   rsi, [rip + name]             # 2nd: %s
    mov   edx, 3                        # 3rd: %d (an int: use the 32-bit register)
    mov   ecx, 2750                     # 4th: %ld (a long: needs the 64-bit register's worth of bits; ecx zero-extends)
    xor   eax, eax                      # al = 0: no floating-point arguments in vector registers
    call  printf@PLT

    lea   rdi, [rip + fmt_dbl]
    movsd xmm0, [rip + avg]             # floating-point arguments go in xmm0, xmm1, ... (not in rsi, rdx, ...)
    mov   eax, 1                        # al = 1: one vector register (xmm0) is used
    call  printf@PLT

    xor   eax, eax
    pop   rbp
    ret
