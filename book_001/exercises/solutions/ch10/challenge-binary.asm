# challenge-binary.asm - convert between decimal and binary, in both directions (made from convert.asm).
# Build: llvm-mc -filetype=obj -triple=x86_64-linux-gnu -g -I ../../../projects/ose-character-manager/lib/ FILE.asm -o x.o && ld -o x x.o
#   a number such as 493    is read as decimal and printed in this base
#   a number written with the prefix 0b is read as binary and printed in decimal
.intel_syntax noprefix

.globl _start
.include "io.inc"

.data
defstr ask, "Number (decimal, or binary with 0b): "
defstr equals, "  = "
defstr nl, "\n"

# one message per status code 1, 2, 3 (the same meanings for both parsers)
msg_table: .quad m_empty, m_digit, m_big
m_empty: .asciz "  error: nothing to convert\n"
m_digit: .asciz "  error: not a digit in that base\n"
m_big:   .asciz "  error: does not fit in 32 bits\n"
defstr long_msg, "  error: line too long\n"

.bss
line:   .skip 64

.text
# parse_binary(rdi = text, rsi = length) -> rax = value, edx = status
#   status 0 = ok, 1 = empty, 2 = a character that is not a binary digit, 3 = does not fit in 32 bits
# value = value * 2 + digit, with "* 2" written as a shift left by 1 bit
parse_binary:
    xor   eax, eax                  # value
    xor   ecx, ecx                  # index
    test  rsi, rsi
    jz    .Lparse_binary_empty
    mov   r8d, 0xFFFFFFFF           # the largest value we accept
.Lparse_binary_next:
    movzx edx, byte ptr [rdi + rcx]
    sub   edx, '0'
    cmp   edx, 1
    ja    .Lparse_binary_not_digit  # unsigned compare: rejects anything but '0'..'1'
    shl   rax, 1
    or    rax, rdx
    cmp   rax, r8
    ja    .Lparse_binary_too_big    # checked at every digit
    inc   ecx
    cmp   rcx, rsi
    jb    .Lparse_binary_next
    xor   edx, edx
    ret
.Lparse_binary_empty:
    xor   eax, eax
    mov   edx, 1
    ret
.Lparse_binary_not_digit:
    xor   eax, eax
    mov   edx, 2
    ret
.Lparse_binary_too_big:
    xor   eax, eax
    mov   edx, 3
    ret

# write_binary(edi = unsigned number): print "0b" and the number in binary, no leading zeros.
write_binary:
    push  rbp
    mov   rbp, rsp
    sub   rsp, 48
    lea   rsi, [rsp + 48]           # rsi = end of the buffer (32 binary digits and the prefix fit)
    mov   eax, edi
.Lwrite_binary_digit:
    mov   edx, eax
    and   edx, 1                    # the lowest digit
    add   dl, '0'
    dec   rsi
    mov   [rsi], dl
    shr   eax, 1
    jnz   .Lwrite_binary_digit
    dec   rsi
    mov   byte ptr [rsi], 'b'
    dec   rsi
    mov   byte ptr [rsi], '0'
    lea   rdx, [rsp + 48]
    sub   rdx, rsi
    mov   rdi, rsi
    mov   rsi, rdx
    call  write_buf
    leave
    ret

# fail(edx = status 1..3): print the matching message
fail:
    lea   rcx, [rip + msg_table]
    mov   rdi, [rcx + rdx*8 - 8]
    jmp   write_z

_start:
.L_start_again:
    say   ask
    mov   rdi, offset line
    mov   esi, 64
    call  read_line
    cmp   rax, -1
    je    .L_start_quit             # end of input
    test  edx, edx
    jnz   .L_start_too_long
    mov   r13, rax                  # r13 = length of the line

    cmp   r13, 2                    # does it start with "0b"?
    jb    .L_start_decimal
    cmp   byte ptr [rip + line], '0'
    jne   .L_start_decimal
    movzx eax, byte ptr [rip + line + 1]
    or    eax, 0x20                 # accept 'X' as well as 'b'
    cmp   eax, 'b'
    jne   .L_start_decimal

    lea   rdi, [rip + line + 2]     # input in this base: skip the two prefix characters
    lea   rsi, [r13 - 2]
    call  parse_binary
    test  edx, edx
    jnz   .L_start_error
    mov   r12d, eax
    say   equals
    mov   edi, r12d
    call  write_num                 # ... print it in decimal
    jmp   .L_start_finish

.L_start_decimal:
    mov   rdi, offset line
    mov   rsi, r13
    call  parse_uint
    test  edx, edx
    jnz   .L_start_error
    mov   r12d, eax
    say   equals
    mov   edi, r12d
    call  write_binary                 # ... print it in binary
.L_start_finish:
    say   nl
    jmp   .L_start_again

.L_start_error:
    call  fail
    jmp   .L_start_again
.L_start_too_long:
    say   long_msg
    jmp   .L_start_again

.L_start_quit:
    say   nl
    mov   eax, 60
    xor   edi, edi
    syscall
