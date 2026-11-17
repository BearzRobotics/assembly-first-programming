# challenge-radix.asm - Chapter 20, independent challenge: a RADIX SORT of 32-bit numbers.
# Four passes of a stable counting sort, one per byte of the number, from the least significant byte to the most. Each pass is
# O(n + 256); no comparisons at all. Stability is what makes it work: after pass k the numbers are in order of their lowest k
# bytes, and the next pass, being stable, keeps that order among numbers whose next byte is equal.
# radix_sort_u32(rdi = array, esi = n, rdx = scratch of n 32-bit numbers). The passes go array -> scratch -> array -> scratch ->
# array, so after the fourth the answer is back in the caller's array and nothing needs copying.
# The driver reads lines of numbers and prints them sorted:  "sorted: a b c".
.intel_syntax noprefix

.globl _start
.include "io.inc"
.include "numbers.inc"

.data
defstr m_sorted, "sorted:"
defstr m_space, " "
defstr m_nl, "\n"
defstr m_bad, "bad number\n"

.bss
line:    .skip 65536
scratch: .skip 4 * MAXN

.text

# radix_pass(rdi = source, rsi = destination, edx = n, ecx = shift (0, 8, 16, or 24))
# destination = source sorted (stably) by the byte (value >> shift) & 255
radix_pass:
    push  rbp
    mov   rbp, rsp
    sub   rsp, 1024                 # the table of 256 counters
    mov   r8, rdi
    mov   r9, rsi
    mov   r10d, edx
    mov   r11d, ecx
    mov   rdi, rsp
    mov   ecx, 256
    xor   eax, eax
    cld
    rep stosd                       # zero the counters
    xor   ecx, ecx
.Lradix_pass_count:
    cmp   ecx, r10d
    jae   .Lradix_pass_sums
    mov   eax, [r8 + rcx*4]
    push  rcx
    mov   ecx, r11d
    shr   eax, cl
    pop   rcx
    movzx eax, al
    inc   dword ptr [rsp + rax*4]
    inc   ecx
    jmp   .Lradix_pass_count
.Lradix_pass_sums:                  # counts -> start positions
    xor   ecx, ecx
    xor   edx, edx
.Lradix_pass_sum:
    mov   eax, [rsp + rcx*4]
    mov   [rsp + rcx*4], edx
    add   edx, eax
    inc   ecx
    cmp   ecx, 256
    jb    .Lradix_pass_sum
    xor   esi, esi                  # i
.Lradix_pass_place:
    cmp   esi, r10d
    jae   .Lradix_pass_done
    mov   edi, [r8 + rsi*4]         # the element
    mov   eax, edi
    mov   ecx, r11d
    shr   eax, cl
    movzx eax, al                   # its byte
    mov   edx, [rsp + rax*4]        # its slot
    inc   dword ptr [rsp + rax*4]
    mov   [r9 + rdx*4], edi
    inc   esi
    jmp   .Lradix_pass_place
.Lradix_pass_done:
    leave
    ret

# radix_sort_u32(rdi = array, esi = n, rdx = scratch)
radix_sort_u32:
    push  rbx
    push  r12
    push  r13
    push  r14
    push  r15
    mov   rbx, rdi
    mov   r12d, esi
    mov   r13, rdx
    xor   r14d, r14d                # the shift: 0, 8, 16, 24
.Lradix_sort_u32_pass:
    mov   rdi, rbx
    mov   rsi, r13
    mov   edx, r12d
    mov   ecx, r14d
    call  radix_pass
    xchg  rbx, r13                  # the destination is the next pass's source
    add   r14d, 8
    cmp   r14d, 32
    jb    .Lradix_sort_u32_pass
    pop   r15
    pop   r14
    pop   r13
    pop   r12
    pop   rbx
    ret

_start:
.L_start_next:
    lea   rdi, [rip + line]
    mov   esi, 65536
    call  read_line
    cmp   rax, -1
    je    .L_start_exit
    lea   rdi, [rip + line]
    mov   rsi, rax
    call  parse_numbers
    test  eax, eax
    js    .L_start_bad
    mov   r12d, eax
    lea   rdi, [rip + nums]
    mov   esi, r12d
    lea   rdx, [rip + scratch]
    call  radix_sort_u32
    say   m_sorted
    xor   ebx, ebx
.L_start_print:
    cmp   ebx, r12d
    jae   .L_start_end
    say   m_space
    mov   edi, [rip + nums + rbx*4]
    call  write_num
    inc   ebx
    jmp   .L_start_print
.L_start_end:
    say   m_nl
    jmp   .L_start_next
.L_start_bad:
    say   m_bad
    jmp   .L_start_next
.L_start_exit:
    mov   eax, 60
    xor   edi, edi
    syscall
