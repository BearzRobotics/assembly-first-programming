# ex6-count-equal.asm - Chapter 20, guided exercise 6: how many elements of a SORTED array equal a key?
# count_equal(rdi = sorted array, esi = n, edx = key) -> eax = upper_bound - lower_bound: two binary searches, no loop over the
# equal elements, so it costs about 2 log2(n) probes however many there are.
# The driver reads lines "KEY N1 N2 ..." (the numbers after the key must be sorted) and prints "count C".
.intel_syntax noprefix

.globl _start
.include "io.inc"
.include "sort.inc"
.include "numbers.inc"

.data
defstr m_count, "count "
defstr m_nl, "\n"
defstr m_bad, "bad numbers\n"

.bss
line: .skip 65536

.text
# count_equal(rdi = sorted array, esi = n, edx = key) -> eax = how many elements equal key
count_equal:
    push  rbx
    push  r12
    push  r13
    push  r14
    mov   rbx, rdi
    mov   r12d, esi
    mov   r13d, edx
    call  lower_bound_u32
    mov   r14d, eax                 # r14 = the first index with element >= key
    mov   rdi, rbx
    mov   esi, r12d
    mov   edx, r13d
    call  upper_bound_u32           # eax = the first index with element > key
    sub   eax, r14d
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
    jle   .L_start_bad              # needs at least a key
    lea   esi, [rax - 1]
    lea   rdi, [rip + nums + 4]
    mov   edx, [rip + nums]
    call  count_equal
    mov   ebx, eax
    say   m_count
    mov   edi, ebx
    call  write_num
    say   m_nl
    jmp   .L_start_next
.L_start_bad:
    say   m_bad
    jmp   .L_start_next
.L_start_exit:
    mov   eax, 60
    xor   edi, edi
    syscall
