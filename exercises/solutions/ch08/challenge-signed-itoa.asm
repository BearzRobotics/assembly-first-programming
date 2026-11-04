; Challenge: signed itoa. A negative number prints a "-" and then its absolute value.
; Method: divide by 10 repeatedly. Each remainder is the next digit, last digit first,
; so we fill a buffer from its END backwards. A digit value 0..9 becomes text by adding '0' (48).
; Build: make    Run: ./itoa
default rel
global _start

section .data
numbers: dd 0, 7, -42, 1234567, -2147483648, 2147483647
count:   equ ($ - numbers) / 4

section .bss
buf:     resb 16                        ; enough for 10 digits + newline
buf_end:

section .text
_start:
    xor   r12d, r12d                    ; r12 = index (syscall would clobber rcx, so not rcx)
.next_number:
    mov   eax, [numbers + r12*4]
    mov   r13d, eax                     ; remember the original (for its sign)
    test  eax, eax
    jns   .positive                     ; sign flag clear: zero or positive
    neg   eax                           ; eax = -eax (-2147483648 becomes 0x80000000, which is right as UNSIGNED 2147483648)
.positive:
    mov   rdi, buf_end
    dec   rdi
    mov   byte [rdi], 10                ; newline goes last in the buffer
    mov   ecx, 10                       ; divisor (rcx is free to use until the syscall)
.digit:
    xor   edx, edx                      ; div divides edx:eax
    div   ecx                           ; eax = eax / 10, edx = eax % 10
    add   dl, '0'                       ; digit value -> character
    dec   rdi
    mov   [rdi], dl
    test  eax, eax
    jnz   .digit                        ; loop until the quotient is 0 (so 0 prints as "0")
    test  r13d, r13d
    jns   .no_sign
    dec   rdi
    mov   byte [rdi], '-'
.no_sign:

    mov   rsi, rdi                      ; first character
    mov   rdx, buf_end
    sub   rdx, rdi                      ; length = end - start
    mov   eax, 1
    mov   edi, 1
    syscall

    inc   r12d
    cmp   r12d, count
    jb    .next_number

    mov   eax, 60
    xor   edi, edi
    syscall
