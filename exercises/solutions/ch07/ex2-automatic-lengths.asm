; Exercise 2: each array has its own automatically computed length.
; Build: make    Debug: gdb ./arrays
default rel
global _start

section .data
bytes:  db 10, 20, 30                   ; 3 elements of 1 byte
words:  dw 1000, 2000, 3000             ; 3 elements of 2 bytes
dwords: dd 100000, 200000, 300000, 400000     ; now 4 elements
dwords_count: equ ($ - dwords) / 4            ; the assembler counts for us: 16 bytes / 4 = 4
qwords: dq 5000000000, 6000000000, 7000000000, 8000000000
qwords_count: equ ($ - qwords) / 8

section .text
_start:
    xor   eax, eax                      ; eax = sum of dwords
    xor   ebx, ebx                      ; rbx = sum of qwords
    xor   ecx, ecx                      ; index
.next:
    add   eax, [dwords + rcx*4]
    inc   ecx
    cmp   ecx, dwords_count
    jb    .next
    xor   ecx, ecx
.next2:
    add   rbx, [qwords + rcx*8]
    inc   ecx
    cmp   ecx, qwords_count
    jb    .next2

    mov   edi, ecx                      ; exit status = count (3); results are in eax and rbx
    mov   eax, 60
    syscall
