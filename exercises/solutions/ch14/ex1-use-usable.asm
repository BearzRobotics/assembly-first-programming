# Exercise 1: growth.asm with ONE change: before resizing, ask mem_usable whether the block already has room.
# (original description follows)
# growth.asm - a growing array of numbers, built on mem_resize. Compare two ways to grow:
#   make growth_by_one    : when full, make room for ONE more element
#   make growth_doubling  : when full, DOUBLE the capacity
# Both push the numbers 1 .. N and then check that the contents are intact (the sum must be N(N+1)/2).
# Build: make    Run: ./growth_doubling    Count the system calls: strace -c -e trace=mmap,munmap ./growth_doubling
# (N and STRATEGY are set on the llvm-mc command line: --defsym N=1000 --defsym STRATEGY=1)
.intel_syntax noprefix

.globl _start
.include "io.inc"
.include "heap.inc"

.ifndef N
.equ N, 1000
.endif
.ifndef STRATEGY
.equ STRATEGY, 1                    # 0 = grow by one element, 1 = double
.endif

.data
.if STRATEGY
defstr s_name, "doubling:   "
.else
defstr s_name, "grow by one:"
.endif
defstr s_pushed, " pushed "
defstr s_cap, " numbers; capacity "
defstr s_resizes, "; storage was resized "
defstr s_times, " times; sum "
defstr s_ok, " (correct)\n"
defstr s_bad, " (WRONG)\n"
defstr s_oom, "out of memory\n"

.text
_start:
    xor   ebx, ebx                  # ebx = count of numbers stored
    xor   r12d, r12d                # r12 = capacity, in numbers
    xor   r13d, r13d                # r13 = the array's address (0 = none yet)
    xor   r14d, r14d                # r14 = number of resizes so far
.L_start_push:
    cmp   ebx, r12d
    jb    .L_start_room             # count < capacity: there is room
.if STRATEGY
    lea   r15d, [r12 + r12]         # double ...
    test  r15d, r15d
    jnz   .L_start_have_cap
    mov   r15d, 1                   # ... starting from 1
.L_start_have_cap:
.else
    lea   r15d, [r12 + 1]           # one more
.endif
    test  r13, r13
    jz    .L_start_must_resize      # no block yet
    mov   rdi, r13
    call  mem_usable                # the block is a whole number of pages: it may already be big enough
    mov   ecx, r15d
    shl   rcx, 2
    cmp   rax, rcx
    jae   .L_start_have_room        # usable >= bytes needed: just count the new capacity, no system call
.L_start_must_resize:
    mov   rdi, r13
    mov   esi, r15d
    shl   rsi, 2                    # bytes = numbers * 4
    call  mem_resize
    test  rax, rax
    jz    .L_start_oom              # ALWAYS check: 0 means no memory (and the old array is still valid)
    mov   r13, rax                  # the array may have MOVED: keep only the new address
    inc   r14d
.L_start_have_room:
    mov   r12d, r15d
.L_start_room:
    lea   eax, [rbx + 1]
    mov   [r13 + rbx*4], eax        # array[count] = count + 1
    inc   ebx
    cmp   ebx, offset N
    jb    .L_start_push
    xor   eax, eax                  # add up the array
    xor   ecx, ecx
.L_start_sum:
    add   eax, [r13 + rcx*4]
    inc   ecx
    cmp   ecx, offset N
    jb    .L_start_sum
    mov   r15d, eax
    say   s_name
    say   s_pushed
    mov   edi, ebx
    call  write_num
    say   s_cap
    mov   edi, r12d
    call  write_num
    say   s_resizes
    mov   edi, r14d
    call  write_num
    say   s_times
    mov   edi, r15d
    call  write_num
    cmp   r15d, N * (N + 1) / 2
    jne   .L_start_wrong
    say   s_ok
    jmp   .L_start_exit
.L_start_wrong:
    say   s_bad
.L_start_exit:
    mov   rdi, r13
    call  mem_free
    mov   eax, 60
    xor   edi, edi
    syscall
.L_start_oom:
    say   s_oom
    mov   eax, 60
    mov   edi, 1
    syscall
