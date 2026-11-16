# dod.asm - the same jobs on the same N characters, stored four different ways. One source file, several programs:
#   make dod_0 ... dod_6      (MODE below; N and R are set with  make N=1000000 R=50)
#
#   MODE  job                                          storage                                   bytes touched per character
#     0   total xp                                     array of 52-byte character records (AoS)  52 (one 4-byte field read)
#     1   total xp                                     array of 8-byte "hot" records             8
#     2   total xp                                     one array of xp values (SoA), one at a time 4
#     3   total xp                                     the same array, four at a time (SSE2)     4
#     4   heal: hp_cur += 1 if below hp_max           array of 52-byte records                  52
#     5   heal                                         arrays hp_cur[] and hp_max[], one at a time 4
#     6   heal                                         the same arrays, eight at a time (SSE2)   4
#
# Every program builds ALL the layouts from the same pseudo-random numbers (that part is not timed), runs R passes of its
# job, and prints a checksum and the time of the passes in milliseconds, so you can see both that the work was done
# and what it cost. check_dod.py compares the checksum with an independent Python model.
.intel_syntax noprefix

.globl _start
.include "io.inc"
.include "character.inc"

.ifndef N
.equ N, 1000000                     # characters (must be a multiple of 8)
.endif
.ifndef R
.equ R, 50                          # passes over the data
.endif
.ifndef MODE
.equ MODE, 0
.endif
.if (N & 7) != 0
.error "N must be a multiple of 8 (the SSE2 loops work on 8 characters at a time)"
.endif

.data
defstr m_sum, "checksum "
defstr m_time, "time "
defstr m_ms, " ms\n"
defstr m_nl, "\n"

.bss
.balign 64
aos:     .skip N * character_size           # array of structures: record i is at aos + i * 52
hot:     .skip N * 8                        # hot records: xp (4), hp_max (2), hp_cur (2)
.balign 64
xp_col:  .skip N * 4                        # structure of arrays: one array per field
.balign 64
hpmax_col: .skip N * 2
.balign 64
hpcur_col: .skip N * 2
.balign 64
level_col: .skip N
ts:      .skip 16                           # struct timespec: seconds (8), nanoseconds (8)

.text
# now_ns() -> rax = time in nanoseconds (CLOCK_MONOTONIC). System call 228 is clock_gettime(clock id, &timespec).
now_ns:
    mov   eax, 228
    mov   edi, 1
    lea   rsi, [rip + ts]
    syscall
    mov   rax, [rip + ts]
    imul  rax, rax, 1000000000
    add   rax, [rip + ts + 8]
    ret

# next_random(r12d) -> r12d: a linear congruential generator, r = r * 1664525 + 1013904223 (mod 2^32)
.macro next_random
    imul  r12d, r12d, 1664525
    add   r12d, 1013904223
.endm

# build(): fill every layout with the same N characters. Per character, two random numbers:
#   xp = bits 20..29 of the first (0..1023), level = 1 + bits 12..14;
#   hp_max = 8 + bits 24..28 of the second (8..39), hp_cur = hp_max - bits 16..18 (hp_max - 7 .. hp_max).
build:
    xor   ebx, ebx                          # i
    mov   r12d, 12345                       # the seed
    lea   r13, [rip + aos]
    lea   r14, [rip + hot]
.Lbuild_next:
    next_random
    mov   eax, r12d
    shr   eax, 20
    and   eax, 1023                         # eax = xp
    mov   ecx, r12d
    shr   ecx, 12
    and   ecx, 7
    inc   ecx                               # ecx = level
    next_random
    mov   edx, r12d
    shr   edx, 24
    and   edx, 31
    add   edx, 8                            # edx = hp_max
    mov   esi, r12d
    shr   esi, 16
    and   esi, 7
    neg   esi
    add   esi, edx                          # esi = hp_cur
    mov   [r13 + character.xp], eax         # AoS: record i (r13 steps by 52 bytes)
    mov   [r13 + character.hp_max], dx
    mov   [r13 + character.hp_cur], si
    mov   [r13 + character.level], cl
    add   r13, character_size
    mov   [r14], eax                        # hot records (r14 steps by 8 bytes)
    mov   [r14 + 4], dx
    mov   [r14 + 6], si
    add   r14, 8
    lea   rdi, [rip + xp_col]               # SoA: field i of each array
    mov   [rdi + rbx*4], eax
    lea   rdi, [rip + hpmax_col]
    mov   [rdi + rbx*2], dx
    lea   rdi, [rip + hpcur_col]
    mov   [rdi + rbx*2], si
    lea   rdi, [rip + level_col]
    mov   [rdi + rbx], cl
    inc   ebx
    cmp   ebx, offset N
    jb    .Lbuild_next
    ret

_start:
    call  build
    call  now_ns
    mov   r15, rax                          # start time
    mov   ebp, offset R                     # passes left

.if MODE <= 3
# ======== job 1: total xp (the sum is kept modulo 2^32, in eax)
.Lpass:
    xor   eax, eax
.if MODE == 0
    lea   rdi, [rip + aos]
    lea   rsi, [rdi + N * character_size]   # end of the array
.Lloop:
    add   eax, [rdi + character.xp]         # one 4-byte field out of every 52 bytes
    add   rdi, character_size
    cmp   rdi, rsi
    jb    .Lloop
.elseif MODE == 1
    lea   rdi, [rip + hot]
    lea   rsi, [rdi + N * 8]
.Lloop:
    add   eax, [rdi]                        # one 4-byte field out of every 8 bytes
    add   rdi, 8
    cmp   rdi, rsi
    jb    .Lloop
.elseif MODE == 2
    lea   rdi, [rip + xp_col]
    lea   rsi, [rdi + N * 4]
.Lloop:
    add   eax, [rdi]                        # every byte fetched is a byte we use
    add   rdi, 4
    cmp   rdi, rsi
    jb    .Lloop
.else
    lea   rdi, [rip + xp_col]
    lea   rsi, [rdi + N * 4]
    pxor  xmm1, xmm1                        # four running sums, one per 32-bit lane
.Lloop:
    movdqu xmm0, [rdi]                      # load four xp values (16 bytes)
    paddd xmm1, xmm0                        # add all four at once
    add   rdi, 16
    cmp   rdi, rsi
    jb    .Lloop
    pshufd xmm0, xmm1, 0x0E                 # fold the four sums into one: lanes 2,3 onto 0,1 ...
    paddd xmm1, xmm0
    pshufd xmm0, xmm1, 0x01                 # ... then lane 1 onto lane 0
    paddd xmm1, xmm0
    movd  eax, xmm1
.endif
    mov   ebx, eax                          # keep the result of this pass
    dec   ebp
    jnz   .Lpass
.else
# ======== job 2: heal. if hp_cur < hp_max then hp_cur += 1. Run R times, everyone ends at hp_max (if R >= 32).
.Lpass:
.if MODE == 4
    lea   rdi, [rip + aos]
    lea   rsi, [rdi + N * character_size]
.Lloop:
    movzx eax, word ptr [rdi + character.hp_cur]
    cmp   ax, [rdi + character.hp_max]
    jae   .Lfull
    inc   eax
    mov   [rdi + character.hp_cur], ax
.Lfull:
    add   rdi, character_size
    cmp   rdi, rsi
    jb    .Lloop
.elseif MODE == 5
    lea   rdi, [rip + hpcur_col]
    lea   rdx, [rip + hpmax_col]
    lea   rsi, [rdi + N * 2]
.Lloop:
    movzx eax, word ptr [rdi]
    cmp   ax, [rdx]
    jae   .Lfull
    inc   eax
    mov   [rdi], ax
.Lfull:
    add   rdi, 2
    add   rdx, 2
    cmp   rdi, rsi
    jb    .Lloop
.else
    lea   rdi, [rip + hpcur_col]
    lea   rdx, [rip + hpmax_col]
    lea   rsi, [rdi + N * 2]
.Lloop:
    movdqu xmm0, [rdi]                      # eight hp_cur values
    movdqu xmm1, [rdx]                      # eight hp_max values
    pcmpgtw xmm1, xmm0                      # each lane: -1 (all ones) where hp_max > hp_cur, else 0
    psubw xmm0, xmm1                        # subtracting -1 adds 1; subtracting 0 changes nothing: no branch
    movdqu [rdi], xmm0
    add   rdi, 16
    add   rdx, 16
    cmp   rdi, rsi
    jb    .Lloop
.endif
    dec   ebp
    jnz   .Lpass
.endif

    call  now_ns
    sub   rax, r15
    mov   r15, rax                          # elapsed nanoseconds

.if MODE >= 4
# the checksum of a heal job: the sum of every hp_cur afterwards (read in the layout the job used)
    xor   ebx, ebx
.if MODE == 4
    lea   rdi, [rip + aos]
    lea   rsi, [rdi + N * character_size]
.Lsum:
    movzx eax, word ptr [rdi + character.hp_cur]
    add   ebx, eax
    add   rdi, character_size
    cmp   rdi, rsi
    jb    .Lsum
.else
    lea   rdi, [rip + hpcur_col]
    lea   rsi, [rdi + N * 2]
.Lsum:
    movzx eax, word ptr [rdi]
    add   ebx, eax
    add   rdi, 2
    cmp   rdi, rsi
    jb    .Lsum
.endif
.endif

    say   m_sum
    mov   edi, ebx
    call  write_num
    say   m_nl
    say   m_time
    mov   rax, r15
    xor   edx, edx
    mov   ecx, 1000000
    div   rcx                               # rax = milliseconds
    mov   edi, eax
    call  write_num
    say   m_ms
    mov   eax, 60
    xor   edi, edi
    syscall
