; arrays.asm - arrays of different element sizes; address = base + index * size.
; Build: make    Debug: gdb ./arrays
default rel
global _start

section .data
bytes:  db 10, 20, 30                   ; 3 elements of 1 byte
words:  dw 1000, 2000, 3000             ; 3 elements of 2 bytes
dwords: dd 100000, 200000, 300000       ; 3 elements of 4 bytes
qwords: dq 5000000000, 6000000000, 7000000000   ; 3 elements of 8 bytes
count:  equ 3

section .text
_start:
    xor   eax, eax                      ; eax = sum of dwords
    xor   ebx, ebx                      ; rbx = sum of qwords
    xor   ecx, ecx                      ; index
.next:
    add   eax, [dwords + rcx*4]         ; scale 4: each element is 4 bytes
    add   rbx, [qwords + rcx*8]         ; scale 8: each element is 8 bytes
    inc   ecx
    cmp   ecx, count
    jb    .next

    mov   edi, ecx                      ; exit status = count (3); results are in eax and rbx
    mov   eax, 60
    syscall
