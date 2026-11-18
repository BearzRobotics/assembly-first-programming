# numbers.inc - read a line of numbers separated by spaces (shared by sorts.asm and bits.asm).
# parse_numbers(rdi = text, rsi = length) stores them in `nums` (32-bit each, at most MAXN) and returns the count.
.intel_syntax noprefix

.equ MAXN, 4096

.bss
nums:    .skip 4 * MAXN

.text

# parse_numbers(rdi = text, rsi = length) -> eax = how many numbers were stored in nums, or -1 (bad number), or -2 (too many)
parse_numbers:
    push  rbx
    push  r12
    push  r13
    push  r14
    push  r15
    mov   rbx, rdi                  # rbx = text
    mov   r12, rsi                  # r12 = length
    xor   r13d, r13d                # r13 = position
    xor   r14d, r14d                # r14 = how many numbers so far
.Lparse_numbers_skip:
    cmp   r13, r12
    jae   .Lparse_numbers_done
    cmp   byte ptr [rbx + r13], ' '
    jne   .Lparse_numbers_token
    inc   r13
    jmp   .Lparse_numbers_skip
.Lparse_numbers_token:
    mov   r15, r13                  # start of the token
.Lparse_numbers_scan:
    cmp   r13, r12
    jae   .Lparse_numbers_end
    cmp   byte ptr [rbx + r13], ' '
    je    .Lparse_numbers_end
    inc   r13
    jmp   .Lparse_numbers_scan
.Lparse_numbers_end:
    cmp   r14d, MAXN
    jae   .Lparse_numbers_many
    lea   rdi, [rbx + r15]
    mov   rsi, r13
    sub   rsi, r15
    call  parse_uint
    test  edx, edx
    jnz   .Lparse_numbers_bad
    lea   rcx, [rip + nums]
    mov   [rcx + r14*4], eax
    inc   r14d
    jmp   .Lparse_numbers_skip
.Lparse_numbers_done:
    mov   eax, r14d
    jmp   .Lparse_numbers_out
.Lparse_numbers_bad:
    mov   eax, -1
    jmp   .Lparse_numbers_out
.Lparse_numbers_many:
    mov   eax, -2
.Lparse_numbers_out:
    pop   r15
    pop   r14
    pop   r13
    pop   r12
    pop   rbx
    ret

