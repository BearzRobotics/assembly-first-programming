# stride.asm - what does a "cache line" cost? A block of WORK bytes of memory is read R times, but only one 4-byte value
# out of every S bytes. S = 4 reads every byte of the block; S = 64 reads one value per 64 bytes; S = 256 skips most of it.
# Build with a different S each time:   make stride_4 stride_16 stride_64 ...
# The block is the same size for every S. As S grows the program does fewer reads: so if cost were per byte USED, it would
# get cheaper at once. It does not.
.intel_syntax noprefix

.globl _start
.include "io.inc"

.ifndef S
.equ S, 16
.endif
.ifndef WORK
.equ WORK, 64 * 1024 * 1024         # bytes of memory in the block (make WORK=...)
.endif
.equ COUNT, WORK / S                # reads per pass
.ifndef R
.equ R, 20
.endif

.data
defstr m_sum, "checksum "
defstr m_time, "time "
defstr m_ms, " ms\n"
defstr m_nl, "\n"

.bss
.balign 4096
buf:     .skip WORK
ts:      .skip 16

.text
now_ns:
    mov   eax, 228
    mov   edi, 1
    lea   rsi, [rip + ts]
    syscall
    mov   rax, [rip + ts]
    imul  rax, rax, 1000000000
    add   rax, [rip + ts + 8]
    ret

_start:
    lea   rdi, [rip + buf]                  # fill: the value at read number i is i (so every S gives the same checksum)
    xor   ecx, ecx
.Lfill:
    mov   [rdi], ecx
    add   rdi, S
    inc   ecx
    cmp   ecx, offset COUNT
    jb    .Lfill
    call  now_ns
    mov   r15, rax
    mov   ebp, offset R
.Lpass:
    xor   eax, eax
    lea   rdi, [rip + buf]
    lea   rsi, [rdi + WORK]
.Lloop:
    add   eax, [rdi]
    add   rdi, S
    cmp   rdi, rsi
    jb    .Lloop
    mov   ebx, eax
    dec   ebp
    jnz   .Lpass
    call  now_ns
    sub   rax, r15
    mov   r15, rax
    say   m_sum
    mov   edi, ebx
    call  write_num
    say   m_nl
    say   m_time
    mov   rax, r15
    xor   edx, edx
    mov   ecx, 1000000
    div   rcx
    mov   edi, eax
    call  write_num
    say   m_ms
    mov   eax, 60
    xor   edi, edi
    syscall
