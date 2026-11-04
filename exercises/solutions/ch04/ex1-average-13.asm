; scores.asm - sum and average six ability scores.
; Result goes to the exit status (a limitation until Chapter 8 teaches printing numbers).
; Build: make    Run: ./scores; echo $?    (expect 11)
default rel
global _start

section .data
scores: db 12, 13, 14, 15, 12, 12    ; STR INT WIS DEX CON CHA, one byte each

section .text
_start:
    movzx eax, byte [scores]        ; eax = 10 (zero-extend one byte to 32 bits)
    movzx ebx, byte [scores + 1]
    add   eax, ebx                  ; eax = 22
    movzx ebx, byte [scores + 2]
    add   eax, ebx
    movzx ebx, byte [scores + 3]
    add   eax, ebx
    movzx ebx, byte [scores + 4]
    add   eax, ebx
    movzx ebx, byte [scores + 5]
    add   eax, ebx                  ; eax = 71, the total

    mov   ecx, 6                    ; divisor
    xor   edx, edx                  ; edx = 0 (div uses edx:eax as the dividend)
    div   ecx                       ; eax = quotient (11), edx = remainder (5)

    mov   edi, eax                  ; exit status = the average
    mov   eax, 60
    syscall
