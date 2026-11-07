# convert.asm - convert between decimal and hexadecimal, in both directions.
# Build: make    Run: ./convert        Try: printf '493\n0x1ED\n255\n0xff\n' | ./convert
#   a number such as 493    is read as decimal and printed in hex:       493 = 0x1ed
#   a number such as 0x1ED  is read as hex      and printed in decimal:  0x1ed = 493
.intel_syntax noprefix

.globl _start
.include "io.inc"

.data
defstr ask, "Number (decimal, or hex with 0x): "
defstr equals, "  = "
defstr nl, "\n"
hexdigits: .ascii "0123456789abcdef"      # the character for each value 0..15: a lookup table (Chapter 7)

# one message per status code 1, 2, 3 (the same meanings for both parsers)
msg_table: .quad m_empty, m_digit, m_big
m_empty: .asciz "  error: nothing to convert\n"
m_digit: .asciz "  error: not a digit in that base\n"
m_big:   .asciz "  error: does not fit in 32 bits\n"
defstr long_msg, "  error: line too long\n"

.bss
line:   .skip 32

.text
# parse_hex(rdi = text, rsi = length) -> rax = value, edx = status
#   status 0 = ok, 1 = empty, 2 = a character that is not 0-9, a-f, A-F, 3 = more than 8 hex digits
# The algorithm is the one from parse_uint with 16 in place of 10: value = value * 16 + digit.
# Because 16 is a power of two, "* 16" is a shift left by 4 bits and "+ digit" is an OR into the empty low bits.
parse_hex:
    xor   eax, eax                  # value
    xor   ecx, ecx                  # index
    test  rsi, rsi
    jz    .Lparse_hex_empty
    cmp   rsi, 8
    ja    .Lparse_hex_too_big       # 9 or more characters cannot fit in 32 bits (leading zeros count)
.Lparse_hex_next:
    movzx edx, byte ptr [rdi + rcx]
    lea   r8d, [rdx - '0']          # r8d = digit value if the character was '0'..'9'
    cmp   r8d, 9
    jbe   .Lparse_hex_have          # unsigned compare: below '0' becomes a huge number
    or    edx, 0x20                 # fold 'A'..'F' to 'a'..'f' (sets bit 5, Chapter 8)
    sub   edx, 'a'
    cmp   edx, 5
    ja    .Lparse_hex_not_digit     # not 'a'..'f' either
    lea   r8d, [rdx + 10]           # 'a' is the value 10
.Lparse_hex_have:
    shl   rax, 4                    # make room: one hex digit is four bits
    or    rax, r8                   # put the digit in the four empty bits
    inc   ecx
    cmp   rcx, rsi
    jb    .Lparse_hex_next
    xor   edx, edx                  # status 0
    ret
.Lparse_hex_empty:
    xor   eax, eax
    mov   edx, 1
    ret
.Lparse_hex_not_digit:
    xor   eax, eax
    mov   edx, 2
    ret
.Lparse_hex_too_big:
    xor   eax, eax
    mov   edx, 3
    ret

# write_hex(edi = unsigned number): print "0x" and the number in lowercase hex, no leading zeros.
# The algorithm is write_num's with 16 in place of 10: the LAST digit comes first, so fill a
# buffer from its end backwards. "% 16" is "AND 15" and "/ 16" is "shift right by 4".
write_hex:
    push  rbp
    mov   rbp, rsp
    sub   rsp, 16
    lea   rsi, [rsp + 16]           # rsi = end of the buffer
    lea   rcx, [rip + hexdigits]
    mov   eax, edi
.Lwrite_hex_digit:
    mov   edx, eax
    and   edx, 0xF                  # the lowest hex digit: 0..15
    mov   dl, [rcx + rdx]           # look up its character
    dec   rsi
    mov   [rsi], dl
    shr   eax, 4                    # drop that digit
    jnz   .Lwrite_hex_digit
    dec   rsi
    mov   byte ptr [rsi], 'x'
    dec   rsi
    mov   byte ptr [rsi], '0'
    lea   rdx, [rsp + 16]
    sub   rdx, rsi                  # length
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
    mov   esi, 32
    call  read_line
    cmp   rax, -1
    je    .L_start_quit             # end of input
    test  edx, edx
    jnz   .L_start_too_long
    mov   r13, rax                  # r13 = length of the line

    cmp   r13, 2                    # does it start with "0x"?
    jb    .L_start_decimal
    cmp   byte ptr [rip + line], '0'
    jne   .L_start_decimal
    movzx eax, byte ptr [rip + line + 1]
    or    eax, 0x20                 # accept 'X' as well as 'x'
    cmp   eax, 'x'
    jne   .L_start_decimal

    lea   rdi, [rip + line + 2]     # hex input: skip the two prefix characters
    lea   rsi, [r13 - 2]
    call  parse_hex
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
    call  write_hex                 # ... print it in hex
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
