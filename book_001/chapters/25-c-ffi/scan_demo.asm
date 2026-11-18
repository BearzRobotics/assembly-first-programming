# scan_demo.asm: sscanf takes ADDRESSES to store into, and returns how many conversions succeeded.
.intel_syntax noprefix

.section .rodata
input: .asciz "3d6+2"
pat:   .asciz "%dd%d+%d"
out:   .asciz "sscanf matched %d items: %d dice, %d sides, bonus %d\n"

.text
.globl main
main:
    push  rbp
    mov   rbp, rsp
    sub   rsp, 16                   # three ints (12 bytes) at [rbp-12], [rbp-8], [rbp-4]; 16 keeps alignment
    mov   dword ptr [rbp - 12], -1  # start with a marker, so we can see if sscanf left it alone
    mov   dword ptr [rbp - 8], -1
    mov   dword ptr [rbp - 4], -1
    lea   rdi, [rip + input]
    lea   rsi, [rip + pat]
    lea   rdx, [rbp - 12]           # &dice
    lea   rcx, [rbp - 8]            # &sides
    lea   r8,  [rbp - 4]            # &bonus
    xor   eax, eax
    call  sscanf@PLT
    mov   esi, eax                  # printf: 2nd argument = the count
    lea   rdi, [rip + out]
    mov   edx, [rbp - 12]
    mov   ecx, [rbp - 8]
    mov   r8d, [rbp - 4]
    xor   eax, eax
    call  printf@PLT
    xor   eax, eax
    leave
    ret
