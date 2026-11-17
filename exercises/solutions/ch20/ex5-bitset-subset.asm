# ex5-bitset-subset.asm - Chapter 20, guided exercise 5: is one set a subset of another, are two sets equal?
# bitset_subset(rdi = a, rsi = b) -> eax = 1 if every bit set in a is also set in b:  a & ~b has no bits at all.
# bitset_equal(rdi = a, rsi = b)  -> eax = 1 if the two sets hold the same bits.
# Both bitsets must have the same len. A word at a time: 64 elements per comparison.
# The driver reads lines "0110 0111" (two rows of 0s and 1s of the same length), builds two bitsets, and prints the answers.
.intel_syntax noprefix

.globl _start
.include "io.inc"
.include "bitset.inc"

.data
defstr m_sub, "subset "
defstr m_eq, " equal "
defstr m_yes, "yes"
defstr m_no, "no"
defstr m_nl, "\n"
defstr m_bad, "bad line\n"

.bss
line: .skip 4096
sets: .skip 2 * bitset_size

.text

# bitset_subset(rdi = a, rsi = b) -> eax = 1 or 0
bitset_subset:
    mov   ecx, [rdi + bitset.len]
    add   ecx, 63
    shr   ecx, 6                    # words in use
    mov   r8, [rdi + bitset.data]
    mov   r9, [rsi + bitset.data]
    xor   edx, edx
.Lbitset_subset_next:
    cmp   edx, ecx
    jae   .Lbitset_subset_yes
    mov   rax, [r9 + rdx*8]         # b's word
    andn  rax, rax, [r8 + rdx*8]    # a & ~b: the bits of a that b lacks
    test  rax, rax
    jnz   .Lbitset_subset_no
    inc   edx
    jmp   .Lbitset_subset_next
.Lbitset_subset_yes:
    mov   eax, 1
    ret
.Lbitset_subset_no:
    xor   eax, eax
    ret

# bitset_equal(rdi = a, rsi = b) -> eax = 1 or 0: subsets of each other (the bits at or above len are always 0, so whole words compare)
bitset_equal:
    mov   ecx, [rdi + bitset.len]
    add   ecx, 63
    shr   ecx, 6
    mov   r8, [rdi + bitset.data]
    mov   r9, [rsi + bitset.data]
    xor   edx, edx
.Lbitset_equal_next:
    cmp   edx, ecx
    jae   .Lbitset_equal_yes
    mov   rax, [r8 + rdx*8]
    cmp   rax, [r9 + rdx*8]
    jne   .Lbitset_equal_no
    inc   edx
    jmp   .Lbitset_equal_next
.Lbitset_equal_yes:
    mov   eax, 1
    ret
.Lbitset_equal_no:
    xor   eax, eax
    ret

# build(rdi = bitset*, rsi = text, rdx = length) -> eax = 1, or 0 if a character is not 0 or 1 or memory ran out
build:
    push  rbx
    push  r12
    push  r13
    mov   rbx, rdi
    mov   r12, rsi
    mov   r13, rdx
    call  bitset_init
.Lbuild_next:
    test  r13, r13
    jz    .Lbuild_ok
    movzx esi, byte ptr [r12]
    sub   esi, '0'
    cmp   esi, 1
    ja    .Lbuild_bad
    mov   rdi, rbx
    call  bitset_push
    test  eax, eax
    jz    .Lbuild_bad
    inc   r12
    dec   r13
    jmp   .Lbuild_next
.Lbuild_ok:
    mov   eax, 1
    jmp   .Lbuild_out
.Lbuild_bad:
    xor   eax, eax
.Lbuild_out:
    pop   r13
    pop   r12
    pop   rbx
    ret

_start:
.L_start_next:
    lea   rdi, [rip + line]
    mov   esi, 4096
    call  read_line
    cmp   rax, -1
    je    .L_start_exit
    mov   r12, rax                  # r12 = length of the line
    lea   rdi, [rip + line]
    xor   ecx, ecx
.L_start_space:                     # find the space between the two rows
    cmp   rcx, r12
    jae   .L_start_bad
    cmp   byte ptr [rdi + rcx], ' '
    je    .L_start_split
    inc   rcx
    jmp   .L_start_space
.L_start_split:
    mov   r13, rcx                  # r13 = length of the first row
    lea   r14, [r12 - 1]
    sub   r14, rcx                  # r14 = length of the second row
    cmp   r13, r14
    jne   .L_start_bad              # the rows must have the same length
    lea   rdi, [rip + sets]
    lea   rsi, [rip + line]
    mov   rdx, r13
    call  build
    test  eax, eax
    jz    .L_start_bad
    lea   rdi, [rip + sets + bitset_size]
    lea   rsi, [rip + line]
    lea   rsi, [rsi + r13 + 1]
    mov   rdx, r14
    call  build
    test  eax, eax
    jz    .L_start_bad
    say   m_sub
    lea   rdi, [rip + sets]
    lea   rsi, [rip + sets + bitset_size]
    call  bitset_subset
    test  eax, eax
    jz    .L_start_sub_no
    say   m_yes
    jmp   .L_start_eq
.L_start_sub_no:
    say   m_no
.L_start_eq:
    say   m_eq
    lea   rdi, [rip + sets]
    lea   rsi, [rip + sets + bitset_size]
    call  bitset_equal
    test  eax, eax
    jz    .L_start_eq_no
    say   m_yes
    jmp   .L_start_end
.L_start_eq_no:
    say   m_no
.L_start_end:
    say   m_nl
    lea   rdi, [rip + sets]
    call  bitset_free
    lea   rdi, [rip + sets + bitset_size]
    call  bitset_free
    jmp   .L_start_next
.L_start_bad:
    say   m_bad
    jmp   .L_start_next
.L_start_exit:
    mov   eax, 60
    xor   edi, edi
    syscall
