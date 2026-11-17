# sortbench.asm - count the comparisons (and time) of one sort on one kind of input (Chapter 20).
# Assemble with  --defsym N=... --defsym ALGO=... --defsym DATA=...
#   ALGO: 0 insertion sort   1 naive quicksort   2 library quicksort   3 quicksort through a callback   4 merge sort of indexes
#         5 counting sort of bytes (the keys are reduced to 0..255)
#   DATA: 0 pseudo-random   1 already sorted   2 sorted backwards   3 every element equal
# Prints "n N", "compares C" (the comparisons: a pure function of the algorithm and the input) and "time T us" (this
# machine, this run: it varies).
.intel_syntax noprefix

.globl _start
.include "io.inc"
.include "sort.inc"
.include "naive.inc"
.include "qsort_cb.inc"

.ifndef N
.equ N, 10000
.endif
.ifndef ALGO
.equ ALGO, 2
.endif
.ifndef DATA
.equ DATA, 0
.endif

.data
defstr m_n, "n "
defstr m_compares, "compares "
defstr m_time, "time "
defstr m_us, " us\n"
defstr m_nl, "\n"

.bss
.balign 64
data:    .skip 4 * N
idx:     .skip 4 * N
scratch: .skip 4 * N
bytes:   .skip N
ts:      .skip 16

.text
now_us:
    mov   eax, 228                  # clock_gettime(CLOCK_MONOTONIC, &ts)
    mov   edi, 1
    lea   rsi, [rip + ts]
    syscall
    mov   rax, [rip + ts + 8]
    xor   edx, edx
    mov   ecx, 1000
    div   rcx                       # nanoseconds / 1000
    mov   rcx, [rip + ts]
    imul  rcx, rcx, 1000000
    add   rax, rcx
    ret

_start:
    xor   ecx, ecx                  # fill data[0 .. N-1]
    mov   r12d, 12345               # the generator's state
.L_start_fill:
    cmp   ecx, N
    jae   .L_start_filled
.if DATA == 0
    imul  r12d, r12d, 1664525       # a linear congruential generator (the one Chapter 16 used)
    add   r12d, 1013904223
    mov   eax, r12d
    shr   eax, 8                    # use the high bits: the low bits of this generator are not random
.elseif DATA == 1
    mov   eax, ecx
.elseif DATA == 2
    mov   eax, N
    sub   eax, ecx
.else
    mov   eax, 7
.endif
    lea   rdx, [rip + data]
    mov   [rdx + rcx*4], eax
    mov   [rip + bytes + rcx], al
    inc   ecx
    jmp   .L_start_fill
.L_start_filled:
    call  now_us
    mov   r13, rax                  # the start time
.if ALGO == 0
    lea   rdi, [rip + data]
    mov   esi, N
    call  insertion_u32
.elseif ALGO == 1
    lea   rdi, [rip + data]
    xor   esi, esi
    mov   edx, N - 1
    call  naive_quick
.elseif ALGO == 2
    lea   rdi, [rip + data]
    mov   esi, N
    call  quick_u32
.elseif ALGO == 3
    lea   rdi, [rip + data]
    mov   esi, N
    lea   rdx, [rip + cmp_u32_ptr]
    call  qsort_cb
.elseif ALGO == 4
    lea   rdi, [rip + idx]
    mov   esi, N
    lea   rdx, [rip + cmp_col_u32]
    lea   rcx, [rip + data]
    lea   r8, [rip + scratch]
    call  argsort
.else
    lea   rdi, [rip + idx]
    lea   rsi, [rip + bytes]
    mov   edx, N
    call  counting_argsort_u8
    xor   eax, eax
.endif
    mov   r14, rax                  # the comparisons
    call  now_us
    sub   rax, r13
    mov   r15, rax                  # the elapsed microseconds
    say   m_n
    mov   edi, N
    call  write_num
    say   m_nl
    say   m_compares
    mov   edi, r14d
    call  write_num
    say   m_nl
    say   m_time
    mov   edi, r15d
    call  write_num
    say   m_us
    mov   eax, 60
    xor   edi, edi
    syscall
