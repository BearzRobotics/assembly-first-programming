# strings.asm - two ways to know where a string ends.
#   1. zero-terminated ("C string"): bytes, then a 0 byte. Length = search for the 0.
#   2. length-prefixed ("Pascal string"): a length byte, then the bytes. Length = read the byte.
# Build: make    Run: ./strings
.intel_syntax noprefix

.globl _start

.data
zstr:   .asciz "Brannoc"                # zero-terminated: 8 bytes in memory
pstr:   .byte 7
        .ascii "Brannoc"                # length-prefixed: 1 + 7 = 8 bytes in memory
newline: .byte 10

.text
_start:
# --- zero-terminated: scan for the 0 byte
    mov   rsi, offset zstr
    xor   edx, edx                      # edx = length so far
.L_start_scan:
    cmp   byte ptr [rsi + rdx], 0
    je    .L_start_found
    inc   edx
    jmp   .L_start_scan
.L_start_found:
    mov   eax, 1                        # write(1, zstr, length)
    mov   edi, 1
    syscall                             # (rsi, edx already set)

    mov   eax, 1                        # newline
    mov   edi, 1
    mov   rsi, offset newline
    mov   edx, 1
    syscall

# --- length-prefixed: read the length byte
    movzx edx, byte ptr [rip + pstr]    # edx = 7
    lea   rsi, [rip + pstr + 1]         # text starts after the length byte
    mov   eax, 1
    mov   edi, 1
    syscall

    mov   eax, 1
    mov   edi, 1
    mov   rsi, offset newline
    mov   edx, 1
    syscall

    mov   eax, 60
    xor   edi, edi
    syscall
