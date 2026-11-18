# broken.asm - a UEFI program that should print "Hello from UEFI!" and instead stops with an exception report from the firmware.
.intel_syntax noprefix
.globl efi_main

.text
efi_main:
    sub   rsp, 40                   # shadow space and alignment: correct
    mov   rdi, [rdx + 64]           # SystemTable->ConOut
    lea   rsi, [rip + msg]          # the string
    call  [rdi + 8]                 # ConOut->OutputString(ConOut, msg)
    xor   eax, eax
    add   rsp, 40
    ret

.section .rdata,"dr"
msg: .short 'H','e','l','l','o',' ','f','r','o','m',' ','U','E','F','I','!',13,10,0
