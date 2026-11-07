# abi_check.asm: a tiny test tool. It calls a function the way a C compiler might rely on, with sentinel values in
# every callee-saved register, and reports which of them the function changed.
#
#   unsigned abi_check(void *function, long a, long b, long c)
#
# It calls function(a, b, c) and returns a bit mask: bit 0 = rbx changed, 1 = rbp, 2 = r12, 3 = r13, 4 = r14, 5 = r15.
# A function that follows the System V convention gives 0.
.intel_syntax noprefix

.macro check reg, value, bit        # if \reg no longer holds \value, set bit \bit in eax
    mov   r10, \value
    cmp   \reg, r10
    je    1f
    or    eax, 1 << \bit
1:
.endm

.globl abi_check
.text
abi_check:
    push  rbp                       # we must preserve these ourselves, because we are about to overwrite them
    push  rbx
    push  r12
    push  r13
    push  r14
    push  r15                       # six pushes + the return address = 56 bytes: rsp is 8 (mod 16)...
    sub   rsp, 8                    # ...and this makes it a multiple of 16 for the call below
    mov   rax, rdi                  # the function to call
    mov   rdi, rsi                  # shift the three test arguments down into rdi, rsi, rdx
    mov   rsi, rdx
    mov   rdx, rcx
    mov   rbx, 0x1111111111111111   # the sentinels
    mov   rbp, 0x2222222222222222
    mov   r12, 0x3333333333333333
    mov   r13, 0x4444444444444444
    mov   r14, 0x5555555555555555
    mov   r15, 0x6666666666666666
    call  rax
    xor   eax, eax                  # the function's own result is not needed
    check rbx, 0x1111111111111111, 0
    check rbp, 0x2222222222222222, 1
    check r12, 0x3333333333333333, 2
    check r13, 0x4444444444444444, 3
    check r14, 0x5555555555555555, 4
    check r15, 0x6666666666666666, 5
    add   rsp, 8
    pop   r15
    pop   r14
    pop   r13
    pop   r12
    pop   rbx
    pop   rbp
    ret
