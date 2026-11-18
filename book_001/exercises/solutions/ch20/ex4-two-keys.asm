# ex4-two-keys.asm - Chapter 20, guided exercise 4: sort by level, then by name, with two STABLE passes.
# The trick: sort by the MINOR key first, then by the MAJOR key, and let stability keep the first order among equal majors.
# The second pass must start from the first pass's order (sort_idx), not from 0..n-1 (argsort fills the index again).
# The program prints both: the right way, and the wrong way (the second pass restarted), to show what stability buys.
# Build: llvm-mc ... -I lib -I chapters/20-sorting-and-bitsets ex4-two-keys.asm   (see check_ch20.py)
.intel_syntax noprefix

.globl _start
.include "io.inc"
.include "sort.inc"

.equ N, 10
.equ NAME_ENTRY, 33                 # (sort.inc's default; the same layout as the party's name column)

.macro entry text
    .byte 2f - 1f
1:  .ascii "\text"
2:  .fill NAME_ENTRY - 1 - (2b - 1b), 1, 0
.endm

.data
levels: .byte 2, 1, 3, 1, 2, 1, 3, 2, 1, 2
names:
    entry "Zenobar"
    entry "Pip"
    entry "Brannoc"
    entry "alder"
    entry "Isolde"
    entry "Zed"
    entry "Aldous"
    entry "bree"
    entry "Mara"
    entry "Cedric"
defstr m_right, "level, then name (two stable passes):\n"
defstr m_wrong, "WRONG (the second pass restarted from 0..n-1, so the names are not in order):\n"
defstr m_space, " "
defstr m_nl, "\n"

.bss
idx:     .skip 4 * N
scratch: .skip 4 * N

.text
# show(): print "level name" for each index in idx
show:
    push  rbx
    xor   ebx, ebx
.Lshow_next:
    cmp   ebx, N
    jae   .Lshow_done
    mov   eax, [rip + idx + rbx*4]
    movzx edi, byte ptr [rip + levels + rax]
    push  rax
    push  rax
    call  write_num
    say   m_space
    pop   rax
    pop   rax
    imul  eax, eax, NAME_ENTRY
    lea   rdi, [rip + names + rax]
    call  write_p
    say   m_nl
    inc   ebx
    jmp   .Lshow_next
.Lshow_done:
    pop   rbx
    ret

_start:
    # the right way: name first (argsort fills idx), then level, continuing from the name order (sort_idx)
    lea   rdi, [rip + idx]
    mov   esi, N
    lea   rdx, [rip + cmp_name]
    lea   rcx, [rip + names]
    lea   r8, [rip + scratch]
    call  argsort
    lea   rdi, [rip + idx]
    mov   esi, N
    lea   rdx, [rip + cmp_col_u8]
    lea   rcx, [rip + levels]
    lea   r8, [rip + scratch]
    call  sort_idx
    say   m_right
    call  show
    # the wrong way: the second pass starts again from 0..n-1
    lea   rdi, [rip + idx]
    mov   esi, N
    lea   rdx, [rip + cmp_col_u8]
    lea   rcx, [rip + levels]
    lea   r8, [rip + scratch]
    call  argsort
    say   m_wrong
    call  show
    mov   eax, 60
    xor   edi, edi
    syscall
