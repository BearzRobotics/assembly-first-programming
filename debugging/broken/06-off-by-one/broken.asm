; broken.asm - total of six ability scores. Should exit with 71. It doesn't.
; Build: make    Run: ./broken; echo $?
default rel
global _start

section .data
scores: db 10, 12, 14, 9, 15, 11
name:   db "Brannoc"

section .text
_start:
    xor   eax, eax                  ; total = 0
    xor   ecx, ecx                  ; index = 0
.next:
    movzx edx, byte [scores + rcx]
    add   eax, edx
    inc   ecx
    cmp   ecx, 6
    jbe   .next                     ; repeat while index <= 6

    mov   edi, eax
    mov   eax, 60
    syscall
