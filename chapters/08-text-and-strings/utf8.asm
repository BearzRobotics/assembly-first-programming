; utf8.asm - bytes are not characters. Count both in a UTF-8 string.
; In UTF-8 every byte of a multi-byte character after the first looks like 10xxxxxx
; ("continuation byte"); count only the bytes that are NOT continuation bytes.
; Exit status = number of characters. Build: make    Run: ./utf8; echo $?   (expect 13)
; The byte count is left in ebx for GDB: p $ebx   (expect 17)
default rel
global _start

section .data
text:   db "naïve café €5"              ; ï and é take 2 bytes each, € takes 3
text_len: equ $ - text

section .text
_start:
    xor   ecx, ecx                      ; index into the bytes
    xor   edi, edi                      ; edi = characters counted
.next:
    movzx eax, byte [text + rcx]
    and   eax, 0xC0                     ; keep the top two bits
    cmp   eax, 0x80                     ; 10xxxxxx ?
    je    .continuation                 ; yes: part of a character already counted
    inc   edi
.continuation:
    inc   ecx
    cmp   ecx, text_len
    jb    .next

    mov   ebx, ecx                      ; ebx = total bytes
    mov   eax, 60                       ; exit(characters)
    syscall
