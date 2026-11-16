# ex4: print time_t 0 as an ISO date: 1970-01-01.  Only the format string and the time differ from timefmt.asm.
.intel_syntax noprefix
.equ TM_SIZE, 56
.section .rodata
format: .asciz "%Y-%m-%d"
out:    .asciz "%s\n"
.text
.globl main
main:
    push  rbp
    mov   rbp, rsp
    sub   rsp, 8 + TM_SIZE + 32     # time_t (8) + struct tm (56) + the text (32) = 96, a multiple of 16: with the return
                                    # address and rbp (16 bytes) the stack stays aligned for the calls
    mov   qword ptr [rbp - 8], 0    # time_t 0
    lea   rdi, [rbp - 8]
    lea   rsi, [rbp - 8 - TM_SIZE]
    call  gmtime_r@PLT
    lea   rdi, [rbp - 8 - TM_SIZE - 32]
    mov   esi, 32
    lea   rdx, [rip + format]
    lea   rcx, [rbp - 8 - TM_SIZE]
    call  strftime@PLT
    lea   rdi, [rip + out]
    lea   rsi, [rbp - 8 - TM_SIZE - 32]
    xor   eax, eax
    call  printf@PLT
    xor   eax, eax
    leave
    ret
