# challenge: sort an array of records by name with qsort, comparing with strcmp.
# record (24 bytes): name (16, zero-terminated) at 0, score (4) at 16, 4 bytes padding.
.intel_syntax noprefix

.equ REC_NAME,  0
.equ REC_SCORE, 16
.equ REC_SIZE,  24

.section .data
        .balign 8
people:
        .asciz "Zoe"
        .skip 12
        .long 17
        .skip 4
        .asciz "Ann"
        .skip 12
        .long 9
        .skip 4
        .asciz "Mira"
        .skip 11
        .long 14
        .skip 4
        .asciz "Bo"
        .skip 13
        .long 12
        .skip 4
.equ PEOPLE_COUNT, 4

.section .rodata
fmt: .asciz "%s: %d\n"

.text
# int by_name(const void *a, const void *b): strcmp of the two names (the name is the first field, so the record's
# address IS the name's address). strcmp is a call, so the stack must be aligned: we enter 8 off, so one push fixes it.
by_name:
    push  rbx                       # alignment (and nothing else needed: strcmp gets rdi and rsi as they are)
    call  strcmp@PLT
    pop   rbx
    ret

.globl main
main:
    push  rbx
    push  r12                       # two pushes: rsp is 8 off a multiple of 16
    sub   rsp, 8
    lea   rdi, [rip + people]
    mov   esi, offset PEOPLE_COUNT
    mov   edx, REC_SIZE
    lea   rcx, [rip + by_name]
    call  qsort@PLT

    xor   ebx, ebx
    lea   r12, [rip + people]
.Lmain_print:
    lea   rdi, [rip + fmt]
    lea   rsi, [r12 + REC_NAME]
    mov   edx, [r12 + REC_SCORE]
    xor   eax, eax
    call  printf@PLT
    add   r12, REC_SIZE
    inc   ebx
    cmp   ebx, offset PEOPLE_COUNT
    jb    .Lmain_print
    xor   eax, eax
    add   rsp, 8
    pop   r12
    pop   rbx
    ret
