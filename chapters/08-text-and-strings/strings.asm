; strings.asm - two ways to know where a string ends.
;   1. zero-terminated ("C string"): bytes, then a 0 byte. Length = search for the 0.
;   2. length-prefixed ("Pascal string"): a length byte, then the bytes. Length = read the byte.
; Build: make    Run: ./strings
default rel
global _start

section .data
zstr:   db "Brannoc", 0                 ; zero-terminated: 8 bytes in memory
pstr:   db 7, "Brannoc"                 ; length-prefixed: 1 + 7 = 8 bytes in memory
newline: db 10

section .text
_start:
    ; --- zero-terminated: scan for the 0 byte
    mov   rsi, zstr
    xor   edx, edx                      ; edx = length so far
.scan:
    cmp   byte [rsi + rdx], 0
    je    .found
    inc   edx
    jmp   .scan
.found:
    mov   eax, 1                        ; write(1, zstr, length)
    mov   edi, 1
    syscall                             ; (rsi, edx already set)

    mov   eax, 1                        ; newline
    mov   edi, 1
    mov   rsi, newline
    mov   edx, 1
    syscall

    ; --- length-prefixed: read the length byte
    movzx edx, byte [pstr]              ; edx = 7
    lea   rsi, [pstr + 1]               ; text starts after the length byte
    mov   eax, 1
    mov   edi, 1
    syscall

    mov   eax, 1
    mov   edi, 1
    mov   rsi, newline
    mov   edx, 1
    syscall

    mov   eax, 60
    xor   edi, edi
    syscall
