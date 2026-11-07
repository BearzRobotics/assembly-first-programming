# histogram.asm - roll 3d6 21600 times with a fixed seed and compare with what theory predicts.
# There are 6*6*6 = 216 equally likely outcomes of 3d6; "ways" says how many give each sum 3..18,
# so over 21600 rolls we expect ways * 100 of each sum.   Build: make    Run: ./histogram
.intel_syntax noprefix

.globl _start
.include "io.inc"
.include "random.inc"

.equ ROLLS, 21600

.data
ways:   .byte 1, 3, 6, 10, 15, 21, 25, 27, 27, 25, 21, 15, 10, 6, 3, 1  # for sums 3..18
defstr head, "sum  observed  expected\n"
defstr gap, "  "
defstr nl, "\n"
bars:   .fill 64, 1, '#'

.bss
counts: .skip 76                     # index = the sum (0..18)

.text
_start:
    mov   edi, 2024                  # fixed seed: the output is the same every run
    call  rng_seed

    xor   r12d, r12d
.L_start_roll:
    mov   edi, 3
    mov   esi, 6
    call  roll_dice                  # 3..18
    inc   dword ptr [counts + rax*4]
    inc   r12d
    cmp   r12d, offset ROLLS
    jb    .L_start_roll

    say   head
    mov   r12d, 3                    # sum
.L_start_row:
    mov   edi, r12d
    mov   esi, 2
    call  write_num_pad              # the sum, 2 columns wide
    say   gap
    mov   r13d, [counts + r12*4]     # observed
    mov   edi, r13d
    mov   esi, 8
    call  write_num_pad
    say   gap
    movzx eax, byte ptr [ways + r12 - 3]
    imul  edi, eax, 100              # expected = ways * 100
    mov   esi, 8
    call  write_num_pad
    say   gap
    mov   rdi, offset bars           # a bar: one '#' for every 50 rolls
    mov   eax, r13d
    xor   edx, edx
    mov   ecx, 50
    div   ecx
    mov   esi, eax
    call  write_buf
    say   nl
    inc   r12d
    cmp   r12d, 18
    jbe   .L_start_row

    mov   eax, 60
    xor   edi, edi
    syscall
