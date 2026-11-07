# sumloop.asm - Chapter 4's six adds, as a loop.
# Build: make    Run: ./sumloop; echo $?    (expect 71)
.intel_syntax noprefix

.globl _start

.data
scores: .byte 10, 12, 14, 9, 15, 11

.text
_start:
    xor   eax, eax                  # total = 0
    xor   ecx, ecx                  # index = 0
.L_start_next:
    movzx edx, byte ptr [scores + rcx] # edx = scores[index]
    add   eax, edx                  # total += scores[index]
    inc   ecx                       # index += 1
    cmp   ecx, 6
    jb    .L_start_next             # repeat while index < 6

    mov   edi, eax                  # exit status = total
    mov   eax, 60
    syscall
