# challenge-bases.asm - convert a number between ANY two bases from 2 to 16.
# Input line:  FROM TO NUMBER      (FROM and TO are written in decimal)
#   10 16 493      ->  1ed          2 10 111101101   ->  493
#   16 2 1ED       ->  111101101    8 16 755         ->  1ed
# Build: llvm-mc -filetype=obj -triple=x86_64-linux-gnu -g -I ../../../projects/ose-character-manager/lib/ challenge-bases.asm -o x.o && ld -o x x.o
# Run:   printf '10 16 493\n2 10 111101101\n' | ./x
#
# Two formulas do all the work, for a base B:
#   text -> value:   value = value * B + digit          for each character, left to right
#   value -> text:   repeatedly divide by B; the remainders, last first, are the digits
.intel_syntax noprefix

.globl _start
.include "io.inc"

.data
defstr ask, "FROM TO NUMBER: "
defstr nl, "\n"
defstr usage_msg, "  error: write three fields, for example   10 16 493\n"
defstr base_msg, "  error: a base must be a decimal number from 2 to 16\n"
defstr digit_msg, "  error: a digit that does not exist in that base\n"
defstr big_msg, "  error: does not fit in 32 bits\n"
hexdigits: .ascii "0123456789abcdef"

.bss
line:   .skip 64

.text
# field(rdi = cursor, rsi = end of line) -> rax = start of the next space-separated field,
#                                          rdx = its length (0 if none), rdi = cursor after it
field:
.Lfield_skip:
    cmp   rdi, rsi
    jae   .Lfield_start
    cmp   byte ptr [rdi], ' '
    jne   .Lfield_start
    inc   rdi
    jmp   .Lfield_skip
.Lfield_start:
    mov   rax, rdi
.Lfield_scan:
    cmp   rdi, rsi
    jae   .Lfield_done
    cmp   byte ptr [rdi], ' '
    je    .Lfield_done
    inc   rdi
    jmp   .Lfield_scan
.Lfield_done:
    mov   rdx, rdi
    sub   rdx, rax
    ret

# parse_base(rdi = text, rsi = length, edx = base 2..16) -> rax = value, edx = status
#   status 0 = ok, 1 = empty, 2 = a digit that does not exist in this base, 3 = does not fit in 32 bits
parse_base:
    mov   r9d, edx                  # r9 = base
    xor   eax, eax
    xor   ecx, ecx
    test  rsi, rsi
    jz    .Lparse_base_empty
    mov   r10d, 0xFFFFFFFF
.Lparse_base_next:
    movzx edx, byte ptr [rdi + rcx]
    lea   r8d, [rdx - '0']
    cmp   r8d, 9
    jbe   .Lparse_base_have
    or    edx, 0x20
    sub   edx, 'a'
    cmp   edx, 5
    ja    .Lparse_base_bad
    lea   r8d, [rdx + 10]
.Lparse_base_have:
    cmp   r8d, r9d
    jae   .Lparse_base_bad          # the digit's value must be below the base
    imul  rax, r9                   # value = value * base + digit
    add   rax, r8
    cmp   rax, r10
    ja    .Lparse_base_big
    inc   ecx
    cmp   rcx, rsi
    jb    .Lparse_base_next
    xor   edx, edx
    ret
.Lparse_base_empty:
    xor   eax, eax
    mov   edx, 1
    ret
.Lparse_base_bad:
    xor   eax, eax
    mov   edx, 2
    ret
.Lparse_base_big:
    xor   eax, eax
    mov   edx, 3
    ret

# write_base(edi = number, esi = base 2..16): print the number's digits (no prefix)
write_base:
    push  rbp
    mov   rbp, rsp
    sub   rsp, 48
    mov   r8d, esi                  # r8 = base
    lea   rsi, [rsp + 48]           # end of the buffer (32 binary digits fit)
    lea   r9, [rip + hexdigits]
    mov   eax, edi
.Lwrite_base_digit:
    xor   edx, edx
    div   r8d                       # eax = quotient, edx = remainder = the last digit
    mov   dl, [r9 + rdx]
    dec   rsi
    mov   [rsi], dl
    test  eax, eax
    jnz   .Lwrite_base_digit
    lea   rdx, [rsp + 48]
    sub   rdx, rsi
    mov   rdi, rsi
    mov   rsi, rdx
    call  write_buf
    leave
    ret

# base_field(rdi = cursor, rsi = end; r14 = end too) -> eax = the next field read as a decimal base 2..16,
#                                      rdi = new cursor, edx = 0 if ok, 1 if not
base_field:
    call  field
    test  rdx, rdx
    jz    .Lbase_field_bad
    mov   r10, rdi                  # keep the cursor (parse_uint changes rdi)
    mov   rdi, rax
    mov   rsi, rdx
    call  parse_uint
    mov   rdi, r10
    lea   rsi, [r14]                # restore rsi = end of line
    test  edx, edx
    jnz   .Lbase_field_bad
    cmp   eax, 2
    jb    .Lbase_field_bad
    cmp   eax, 16
    ja    .Lbase_field_bad
    xor   edx, edx
    ret
.Lbase_field_bad:
    mov   edx, 1
    ret

_start:
.L_start_again:
    say   ask
    mov   rdi, offset line
    mov   esi, 64
    call  read_line
    cmp   rax, -1
    je    .L_start_quit
    lea   r14, [rip + line]
    add   r14, rax                  # r14 = end of the line
    lea   rdi, [rip + line]         # rdi = cursor
    mov   rsi, r14

    call  base_field                # FROM
    test  edx, edx
    jnz   .L_start_bad_base
    mov   r12d, eax
    call  base_field                # TO
    test  edx, edx
    jnz   .L_start_bad_base
    mov   r15d, eax

    mov   rsi, r14
    call  field                     # NUMBER
    test  rdx, rdx
    jz    .L_start_usage
    mov   rbx, rdi                  # cursor after the number
    mov   rdi, rax
    mov   rsi, rdx
    mov   edx, r12d
    call  parse_base
    test  edx, edx
    jnz   .L_start_error
    mov   r13d, eax                 # keep the value
    mov   rdi, rbx                  # anything after the number is a mistake
    mov   rsi, r14
    call  field
    test  rdx, rdx
    jnz   .L_start_usage
    mov   edi, r13d
    mov   esi, r15d
    call  write_base
    say   nl
    jmp   .L_start_again

.L_start_error:
    cmp   edx, 1
    je    .L_start_usage
    cmp   edx, 2
    je    .L_start_digit
    say   big_msg
    jmp   .L_start_again
.L_start_digit:
    say   digit_msg
    jmp   .L_start_again
.L_start_bad_base:
    say   base_msg
    jmp   .L_start_again
.L_start_usage:
    say   usage_msg
    jmp   .L_start_again

.L_start_quit:
    say   nl
    mov   eax, 60
    xor   edi, edi
    syscall
