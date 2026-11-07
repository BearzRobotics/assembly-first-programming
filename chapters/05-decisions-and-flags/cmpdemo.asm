# cmpdemo.asm - the same bits, compared two ways.
# Build: make    Run: ./cmpdemo; echo $?
# Exit status bit 0 is set if the unsigned test says "above";
# bit 1 is set if the signed test says "greater".
.intel_syntax noprefix

.globl _start

.text
_start:
    mov   eax, -1           # bits: 0xFFFFFFFF
    mov   ebx, 1
    xor   edi, edi          # edi = 0

    cmp   eax, ebx          # compare eax with ebx (sets the flags)
    jbe   .L_start_not_above # unsigned: jump if eax <= ebx
    or    edi, 1            # unsigned says eax is above ebx
.L_start_not_above:
    cmp   eax, ebx          # compare again: `or` changed the flags
    jle   .L_start_not_greater # signed: jump if eax <= ebx
    or    edi, 2            # signed says eax is greater than ebx
.L_start_not_greater:
    mov   eax, 60
    syscall
