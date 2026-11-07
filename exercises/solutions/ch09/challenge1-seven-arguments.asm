# Challenge 1: a function with SEVEN arguments. The first six travel in registers; the seventh goes on the stack.
# sum7(a..g) = a+b+c+d+e+f+g
.intel_syntax noprefix

.globl _start
.text
sum7:                           # at entry: [rsp] = return address, [rsp+8] = 7th argument
    lea   eax, [rdi + rsi]
    add   eax, edx
    add   eax, ecx
    add   eax, r8d
    add   eax, r9d
    add   eax, [rsp + 8]        # the stacked argument
    ret
_start:
    mov   edi, 1
    mov   esi, 2
    mov   edx, 3
    mov   ecx, 4
    mov   r8d, 5
    mov   r9d, 6
    sub   rsp, 8                # padding: after the push below, rsp must be a multiple of 16 at the call
    push  7                     # 7th argument
    call  sum7                  # 28
    add   rsp, 16               # remove the argument and the padding
    mov   edi, eax
    mov   eax, 60
    syscall
