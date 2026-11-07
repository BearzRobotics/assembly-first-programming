# shifts.asm - shifts, rotates, and bit tests, with a self-check.
# Build: make    Run: ./shifts; echo $?     (0 = every check passed; N = check number N failed)
# Each check sets edi to its number first (mov does not change the flags), then compares;
# if the compare fails we jump to `fail`, which exits with that number.
.intel_syntax noprefix

.globl _start

.text
_start:
    # --- splitting a byte into two nibbles (4-bit halves) ---
    mov   al, 0xB7
    mov   cl, al
    shr   cl, 4                 # high nibble: shift right 4, the low 4 bits fall off
    and   al, 0x0F              # low nibble: mask off the high 4 bits
    mov   edi, 1
    cmp   cl, 0xB
    jne   fail
    mov   edi, 2
    cmp   al, 0x7
    jne   fail

    # --- shifts multiply and divide by powers of two ---
    mov   eax, 5
    shl   eax, 3                # 5 * 2^3
    mov   edi, 3
    cmp   eax, 40
    jne   fail
    shr   eax, 2                # 40 / 2^2  (unsigned: zeros come in on the left)
    mov   edi, 4
    cmp   eax, 10
    jne   fail

    # --- the two right shifts differ for negative numbers ---
    mov   eax, -16
    sar   eax, 2                # arithmetic: the sign bit is copied in, so -16 / 4 = -4
    mov   edi, 5
    cmp   eax, -4
    jne   fail
    mov   eax, -16
    shr   eax, 2                # logical: zeros come in, so the result is a big positive number
    mov   edi, 6
    cmp   eax, 0x3FFFFFFC
    jne   fail

    # --- the carry flag catches the last bit shifted out ---
    mov   bl, 0x81              # 1000 0001
    shl   bl, 1                 # 0000 0010, and the top 1 went into CF
    setc  dl                    # dl = CF (setc does not change the flags)
    mov   edi, 7
    cmp   bl, 0x02
    jne   fail
    mov   edi, 8
    cmp   dl, 1
    jne   fail

    # --- rotates: bits that fall off one end come back in at the other ---
    mov   bl, 0x81
    rol   bl, 1                 # 1000 0001 -> 0000 0011
    mov   edi, 9
    cmp   bl, 0x03
    jne   fail
    mov   bl, 0x81
    ror   bl, 1                 # 1000 0001 -> 1100 0000
    mov   edi, 10
    cmp   bl, 0xC0
    jne   fail
    stc                         # set the carry flag
    mov   al, 0x40
    rcl   al, 1                 # rotate THROUGH carry: CF enters at the bottom: 0100 0000 -> 1000 0001
    mov   edi, 11
    cmp   al, 0x81
    jne   fail

    # --- multiplying by 10 with shifts and an add: x*10 = x*8 + x*2 ---
    mov   eax, 7
    lea   ecx, [rax*8]
    lea   edx, [rax*2]
    add   ecx, edx
    mov   edi, 12
    cmp   ecx, 70
    jne   fail

    # --- testing, setting, clearing single bits ---
    mov   eax, 0b1000
    bt    eax, 3                # copy bit 3 into CF
    setc  dl
    mov   edi, 13
    cmp   dl, 1
    jne   fail
    bt    eax, 2
    setc  dl
    mov   edi, 14
    cmp   dl, 0
    jne   fail
    xor   eax, eax
    bts   eax, 5                # set bit 5
    mov   edi, 15
    cmp   eax, 32
    jne   fail
    btr   eax, 5                # reset (clear) bit 5
    mov   edi, 16
    test  eax, eax
    jnz   fail

    # --- a variable shift count must be in cl ---
    mov   ecx, 3
    mov   eax, 1
    shl   eax, cl
    mov   edi, 17
    cmp   eax, 8
    jne   fail

    xor   edi, edi              # all checks passed: exit status 0
fail:
    mov   eax, 60               # exit(edi)
    syscall
