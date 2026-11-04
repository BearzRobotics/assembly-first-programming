; sumloop.asm - Chapter 4's six adds, as a loop.
; Build: make    Run: ./sumloop; echo $?    (expect 71)
default rel
global _start

section .data
scores: db 10, 12, 14, 9, 15, 11

section .text
_start:
    xor   eax, eax                  ; total = 0
    xor   ecx, ecx                  ; index = 0
.next:
    movzx edx, byte [scores + rcx]  ; edx = scores[index]
    add   eax, edx                  ; total += scores[index]
    inc   ecx                       ; index += 1
    cmp   ecx, 3
    jb    .next                     ; repeat while index < 6

    mov   edi, eax                  ; exit status = total
    mov   eax, 60
    syscall
