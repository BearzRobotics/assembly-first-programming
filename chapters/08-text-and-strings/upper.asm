; upper.asm - convert ASCII lowercase letters to uppercase, in place.
; 'a'..'z' are 97..122 and 'A'..'Z' are 65..90: they differ by 32.
; Build: make    Run: ./upper
default rel
global _start

section .data
text:   db "Brannoc Thistledown, level 1", 10
text_len: equ $ - text                  ; the writable .data section lets us modify it

section .text
_start:
    xor   ecx, ecx                      ; index
.next:
    movzx eax, byte [text + rcx]
    mov   edx, eax
    sub   edx, 'a'                      ; 0..25 if the byte was a lowercase letter
    cmp   edx, 'z' - 'a'
    ja    .skip                         ; unsigned compare: also rejects bytes below 'a'
    sub   eax, 32                       ; 'b' (98) -> 'B' (66)
    mov   [text + rcx], al
.skip:
    inc   ecx
    cmp   ecx, text_len
    jb    .next

    mov   eax, 1
    mov   edi, 1
    mov   rsi, text
    mov   edx, text_len
    syscall

    mov   eax, 60
    xor   edi, edi
    syscall
