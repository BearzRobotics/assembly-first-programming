# wide.asm - arithmetic whose result is wider than one register: mul, idiv, neg, adc/sbb, sign extension.
# Build: make    Run: ./wide; echo $?     (0 = every check passed; N = check number N failed)
.intel_syntax noprefix

.globl _start

.text
_start:
    # --- mul: unsigned multiply; rdx:rax = rax * operand (the answer is twice as wide) ---
    mov   rax, -1               # 0xFFFFFFFFFFFFFFFF, the largest 64-bit number
    mov   rcx, 2
    mul   rcx                   # rdx:rax = 0x1_FFFFFFFFFFFFFFFE
    mov   edi, 1
    cmp   rdx, 1
    jne   fail
    mov   rbx, -2               # 0xFFFFFFFFFFFFFFFE
    mov   edi, 2
    cmp   rax, rbx
    jne   fail

    # --- imul with ONE operand is the signed version of the same thing ---
    mov   rax, -3
    mov   rcx, 5
    imul  rcx                   # rdx:rax = -15; rdx holds the sign (all ones) for a negative result
    mov   edi, 3
    cmp   rax, -15
    jne   fail
    mov   edi, 4
    cmp   rdx, -1
    jne   fail

    # --- neg: two's complement, i.e. multiply by -1 ---
    mov   eax, 5
    neg   eax
    mov   edi, 5
    cmp   eax, -5
    jne   fail

    # --- signed division: cqo extends the sign of rax into rdx, then idiv ---
    mov   rax, -17
    cqo                         # rdx:rax = -17 as a 128-bit number (rdx = all ones)
    mov   rcx, 5
    idiv  rcx                   # quotient -3 (rounded toward zero), remainder -2
    mov   edi, 6
    cmp   rax, -3
    jne   fail
    mov   edi, 7
    cmp   rdx, -2
    jne   fail

    # --- adc / sbb: carry the carry flag into the next-higher half (a 128-bit add and subtract) ---
    mov   rdx, 1                # the 128-bit number 1:FFFFFFFFFFFFFFFF  (high:low)
    mov   rax, -1
    add   rax, 1                # low half: FFFFFFFFFFFFFFFF + 1 = 0 and a CARRY
    adc   rdx, 0                # high half: 1 + 0 + carry = 2
    mov   edi, 8
    test  rax, rax
    jnz   fail
    mov   edi, 9
    cmp   rdx, 2
    jne   fail
    sub   rax, 1                # low half: 0 - 1 = FFFFFFFFFFFFFFFF with a BORROW
    sbb   rdx, 0                # high half: 2 - 0 - borrow = 1
    mov   edi, 10
    cmp   rax, -1
    jne   fail
    mov   edi, 11
    cmp   rdx, 1
    jne   fail

    # --- sign extension (movsx) against zero extension (movzx) ---
    mov   al, 0xFF              # as a signed byte this is -1; as an unsigned byte, 255
    movsx ecx, al               # copy the sign bit upward: 0xFFFFFFFF
    movzx edx, al               # fill with zeros: 0x000000FF
    mov   edi, 12
    cmp   ecx, -1
    jne   fail
    mov   edi, 13
    cmp   edx, 255
    jne   fail

    xor   edi, edi              # all checks passed
fail:
    mov   eax, 60               # exit(edi)
    syscall
