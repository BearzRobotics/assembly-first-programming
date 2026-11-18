# Exercise 5 (Chapter 28): a function with five arguments in the Microsoft x64 convention.
#   sum5(a, b, c, d, e): the first four arrive in ecx, edx, r8d, r9d; the fifth is on the STACK, above the return address and the
#   caller's 32 bytes of shadow space: at [rsp + 40] on entry (8 for the return address, 32 for the shadow space).
# (System V, Chapter 25, would use edi, esi, edx, ecx, r8d and put nothing on the stack for five arguments.)
.intel_syntax noprefix
.include "uefi.inc"
.globl efi_main
.data
t_a:     .asciz "sum5(1, 2, 3, 4, 5) = "
t_nl:    .asciz "\n"
.text
sum5:
    lea   eax, [rcx + rdx]
    add   eax, r8d
    add   eax, r9d
    add   eax, [rsp + 40]           # the fifth argument
    ret
efi_main:
    push  rbx                       # rbx belongs to our caller (the firmware): save it, we use it below
    sub   rsp, 48                   # entry 8 mod 16, one push: a multiple of 16; 32 shadow space + the fifth argument's slot at [rsp + 32]
    call  uefi_init
    mov   ecx, 1
    mov   edx, 2
    mov   r8d, 3
    mov   r9d, 4
    mov   dword ptr [rsp + 32], 5   # the fifth argument goes right above the shadow space
    call  sum5
    mov   ebx, eax
    lea   rcx, [rip + t_a]
    call  puta
    mov   ecx, ebx
    call  put_dec
    lea   rcx, [rip + t_nl]
    call  puta
    xor   eax, eax
    add   rsp, 48
    pop   rbx
    ret
