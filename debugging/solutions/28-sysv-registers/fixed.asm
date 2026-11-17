# fixed.asm - the same program with the call made the way the Microsoft x64 convention wants it (arguments in rcx and rdx), and then,
# to settle the diagnosis, it prints the image handle it was given: the value that the exception report showed in RCX.
.intel_syntax noprefix
.include "uefi.inc"
.globl efi_main

.data
t_handle: .asciz "image handle: "
t_nl:     .asciz "\n"
.section .rdata,"dr"
msg: .short 'H','e','l','l','o',' ','f','r','o','m',' ','U','E','F','I','!',13,10,0

.text
efi_main:
    push  rbx
    sub   rsp, 32                   # entry 8 mod 16, one push: a multiple of 16
    mov   rbx, rcx                  # keep the image handle
    call  uefi_init
    mov   rcx, [rip + conout]       # first argument: ConOut (rcx, not rdi)
    lea   rdx, [rip + msg]          # second argument: the string (rdx, not rsi)
    call  [rcx + OUT_OUTPUT_STRING] # ConOut->OutputString(ConOut, msg)
    lea   rcx, [rip + t_handle]
    call  puta
    mov   rcx, rbx
    call  put_hex
    lea   rcx, [rip + t_nl]
    call  puta
    xor   eax, eax
    add   rsp, 32
    pop   rbx
    ret
