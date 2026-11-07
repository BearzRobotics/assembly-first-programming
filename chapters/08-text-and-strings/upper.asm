# upper.asm - convert ASCII lowercase letters to uppercase, in place.
# 'a'..'z' are 97..122 and 'A'..'Z' are 65..90: they differ by 32.
# Build: make    Run: ./upper
.intel_syntax noprefix

.globl _start

.data
text:   .ascii "Brannoc Thistledown, level 1\n"
.equ text_len, . - text                 # the writable .data section lets us modify it

.text
_start:
    xor   ecx, ecx                      # index
.L_start_next:
    movzx eax, byte ptr [text + rcx]
    mov   edx, eax
    sub   edx, 'a'                      # 0..25 if the byte was a lowercase letter
    cmp   edx, 'z' - 'a'
    ja    .L_start_skip                 # unsigned compare: also rejects bytes below 'a'
    sub   eax, 32                       # 'b' (98) -> 'B' (66)
    mov   [text + rcx], al
.L_start_skip:
    inc   ecx
    cmp   ecx, offset text_len
    jb    .L_start_next

    mov   eax, 1
    mov   edi, 1
    mov   rsi, offset text
    mov   edx, offset text_len
    syscall

    mov   eax, 60
    xor   edi, edi
    syscall
