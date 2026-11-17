# doc-levels.asm - Chapter 18, documentation exercise: how many LEVELS does a heap of n elements have?
# Level 0 holds 1 element, level 1 holds 2, level 2 holds 4, ...: levels 0..L-1 hold 2^L - 1 elements together, so a heap
# of n elements has  floor(log2(n)) + 1  levels. floor(log2(n)) is the position of the highest 1 bit of n, which is what the
# instruction BSR ("bit scan reverse") computes. The Intel manual says what BSR does when n is 0: the destination is
# UNDEFINED and ZF = 1. So 0 must be tested BEFORE using the result.
# Input: one number per line.  Output: "N elements: L levels"
.intel_syntax noprefix

.globl _start
.include "io.inc"

.data
defstr m_el, " elements: "
defstr m_lv, " levels\n"
defstr m_bad, "bad number\n"

.bss
line: .skip 32

.text
# levels(edi = n) -> eax = the number of levels of a heap of n elements (0 for n = 0)
levels:
    xor   eax, eax
    test  edi, edi
    jz    .Llevels_out              # BSR of 0 leaves its destination undefined, so do not use it
    bsr   eax, edi                  # eax = floor(log2(n))
    inc   eax
.Llevels_out:
    ret

_start:
.L_start_read:
    lea   rdi, [rip + line]
    mov   esi, 32
    call  read_line
    cmp   rax, -1
    je    .L_start_exit
    lea   rdi, [rip + line]
    mov   rsi, rax
    call  parse_uint
    test  edx, edx
    jnz   .L_start_bad
    mov   r12d, eax
    mov   edi, eax
    call  write_num
    say   m_el
    mov   edi, r12d
    call  levels
    mov   edi, eax
    call  write_num
    say   m_lv
    jmp   .L_start_read
.L_start_bad:
    say   m_bad
    jmp   .L_start_read
.L_start_exit:
    mov   eax, 60
    xor   edi, edi
    syscall
