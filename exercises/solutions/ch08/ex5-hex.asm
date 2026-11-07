# Exercise 5: print numbers in hexadecimal. Divide by 16; look each digit up in a table.
# Method: divide by 10 repeatedly. Each remainder is the next digit, last digit first,
# so we fill a buffer from its END backwards. A digit value 0..9 becomes text by adding '0' (48).
# Build: make    Run: ./itoa
.intel_syntax noprefix

.globl _start

.data
hexdigits: .ascii "0123456789ABCDEF"
numbers: .long 0, 255, 4096, 4294967295
.equ count, (. - numbers) / 4

.bss
buf:    .skip 16                        # enough for 10 digits + newline
buf_end:

.text
_start:
    xor   r12d, r12d                    # r12 = index (syscall would clobber rcx, so not rcx)
.L_start_next_number:
    mov   eax, [numbers + r12*4]
    mov   rdi, offset buf_end
    dec   rdi
    mov   byte ptr [rdi], 10            # newline goes last in the buffer
    mov   ecx, 16                       # divisor
.L_start_digit:
    xor   edx, edx                      # div divides edx:eax
    div   ecx                           # eax = eax / 10, edx = eax % 10
    movzx edx, dl
    mov   dl, [hexdigits + rdx]         # digit value -> character, by table lookup
    dec   rdi
    mov   [rdi], dl
    test  eax, eax
    jnz   .L_start_digit                # loop until the quotient is 0 (so 0 prints as "0")

    mov   rsi, rdi                      # first character
    mov   rdx, offset buf_end
    sub   rdx, rdi                      # length = end - start
    mov   eax, 1
    mov   edi, 1
    syscall

    inc   r12d
    cmp   r12d, offset count
    jb    .L_start_next_number

    mov   eax, 60
    xor   edi, edi
    syscall
