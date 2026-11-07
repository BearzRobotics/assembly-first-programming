# broken.asm - total of six ability scores. Should exit with 71. It doesn't.
# Build: make    Run: ./broken; echo $?
.intel_syntax noprefix

.globl _start

.data
scores: .byte 10, 12, 14, 9, 15, 11
name:   .ascii "Brannoc"

.text
_start:
    xor   eax, eax                  # total = 0
    xor   ecx, ecx                  # index = 0
.L_start_next:
    movzx edx, byte ptr [scores + rcx]
    add   eax, edx
    inc   ecx
    cmp   ecx, 6
    jbe   .L_start_next             # repeat while index <= 6

    mov   edi, eax
    mov   eax, 60
    syscall
