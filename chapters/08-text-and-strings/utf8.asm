# utf8.asm - bytes are not characters. Count both in a UTF-8 string.
# In UTF-8 every byte of a multi-byte character after the first looks like 10xxxxxx
# ("continuation byte"); count only the bytes that are NOT continuation bytes.
# Exit status = number of characters. Build: make    Run: ./utf8; echo $?   (expect 13)
# The byte count is left in ebx for GDB: p $ebx   (expect 17)
.intel_syntax noprefix

.globl _start

.data
text:   .ascii "naïve café €5"          # ï and é take 2 bytes each, € takes 3
.equ text_len, . - text

.text
_start:
    xor   ecx, ecx                      # index into the bytes
    xor   edi, edi                      # edi = characters counted
.L_start_next:
    movzx eax, byte ptr [text + rcx]
    and   eax, 0xC0                     # keep the top two bits
    cmp   eax, 0x80                     # 10xxxxxx ?
    je    .L_start_continuation         # yes: part of a character already counted
    inc   edi
.L_start_continuation:
    inc   ecx
    cmp   ecx, offset text_len
    jb    .L_start_next

    mov   ebx, ecx                      # ebx = total bytes
    mov   eax, 60                       # exit(characters)
    syscall
