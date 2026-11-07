# fixed.asm - keeps a running total of scores, then resets three limits. The total should still be 30 afterwards.
# Build: make    Run: ./broken
.intel_syntax noprefix

.globl _start
.include "io.inc"

.data
limits: .long 5, 5, 5               # three limits
total:  .long 0                     # the running total of scores
defstr m_before, "total before reset: "
defstr m_after, "total after reset:  "
defstr nl, "\n"

.text
_start:
    mov   edi, 10
    call  add_score
    mov   edi, 10
    call  add_score
    mov   edi, 10
    call  add_score
    say   m_before
    mov   edi, [rip + total]
    call  write_num
    say   nl
    call  clear_limits
    say   m_after
    mov   edi, [rip + total]
    call  write_num
    say   nl
    mov   eax, 60
    xor   edi, edi
    syscall

# add_score(edi = score): add it to the total
add_score:
    add   [rip + total], edi
    ret

# clear_limits(): set every limit to 0
clear_limits:
    lea   rdx, [rip + limits]
    xor   ecx, ecx
.Lclear_limits_next:
    mov   dword ptr [rdx + rcx*4], 0
    inc   ecx
    cmp   ecx, 3
    jb    .Lclear_limits_next      # "while ecx < 3": the valid indexes are 0, 1, 2
    ret
