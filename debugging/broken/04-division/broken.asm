# broken.asm - average of six ability scores. It crashes. Find out why.
# Build: make    Run: ./broken
.intel_syntax noprefix

.globl _start

.data
scores: .byte 10, 12, 14, 9, 15, 11

.text
_start:
    xor   eax, eax                  # running total = 0
    movzx edx, byte ptr [rip + scores] # use edx as the scratch register
    add   eax, edx
    movzx edx, byte ptr [rip + scores + 1]
    add   eax, edx
    movzx edx, byte ptr [rip + scores + 2]
    add   eax, edx
    movzx edx, byte ptr [rip + scores + 3]
    add   eax, edx
    movzx edx, byte ptr [rip + scores + 4]
    add   eax, edx
    movzx edx, byte ptr [rip + scores + 5]
    add   eax, edx                  # eax = 71

    mov   ecx, 6
    div   ecx                       # average = eax / ecx

    mov   edi, eax
    mov   eax, 60
    syscall
