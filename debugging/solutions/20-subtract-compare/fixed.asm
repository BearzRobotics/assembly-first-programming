# fixed.asm - list a small roster from the LEAST experienced character to the MOST (ascending xp), without moving the data:
# an argsort of the xp column with a comparison callback of the program's own. It builds, runs, and prints a list.
# The fix: compare, do not subtract (see the README of this directory).
.intel_syntax noprefix

.globl _start
.include "io.inc"
.include "sort.inc"

.equ N, 8
.equ NAME_ENTRY, 33

.macro entry text
    .byte 2f - 1f
1:  .ascii "\text"
2:  .fill NAME_ENTRY - 1 - (2b - 1b), 1, 0
.endm

.data
xp:     .long 100, 3000000000, 50, 2500000000, 0, 4294967295, 2200000000, 70000
names:
    entry "Brannoc"
    entry "Isolde"
    entry "Pip"
    entry "Zenobar"
    entry "Mara"
    entry "Cedric"
    entry "Alder"
    entry "Bree"
defstr m_title, "By experience, least first:\n"
defstr m_space, "  xp "
defstr m_nl, "\n"

.bss
idx:     .skip 4 * N
scratch: .skip 4 * N

.text
# cmp_xp(rdi = the xp column, esi = i, edx = j) -> eax = negative, 0, or positive: does character i have less xp than j?
cmp_xp:
    mov   ecx, [rdi + rsi*4]
    xor   eax, eax
    cmp   ecx, [rdi + rdx*4]
    seta  al                        # 1 if xp[i] > xp[j] (unsigned)
    sbb   eax, 0                    # minus 1 if xp[i] < xp[j]: the carry flag is "below" for an unsigned compare
    ret

_start:
    lea   rdi, [rip + idx]
    mov   esi, N
    lea   rdx, [rip + cmp_xp]
    lea   rcx, [rip + xp]
    lea   r8, [rip + scratch]
    call  argsort
    say   m_title
    xor   ebx, ebx
.L_start_row:
    cmp   ebx, N
    jae   .L_start_done
    mov   eax, [rip + idx + rbx*4]
    imul  edx, eax, NAME_ENTRY
    lea   rdi, [rip + names + rdx]
    mov   r12d, eax
    call  write_p
    say   m_space
    mov   edi, [rip + xp + r12*4]
    call  write_num
    say   m_nl
    inc   ebx
    jmp   .L_start_row
.L_start_done:
    mov   eax, 60
    xor   edi, edi
    syscall
