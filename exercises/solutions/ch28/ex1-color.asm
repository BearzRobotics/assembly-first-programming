# Exercise 1 (Chapter 28): print in colour. SetAttribute(ConOut, attribute): foreground in bits 0-3, background in bits 4-6
# (UEFI specification, EFI_SIMPLE_TEXT_OUTPUT_PROTOCOL.SetAttribute). 0x1E = yellow (0xE) on blue (0x1). The attribute stays in
# force until changed, so the program puts the old one back (light gray on black, 0x07) before it returns.
.intel_syntax noprefix
.include "uefi.inc"
.globl efi_main
.data
yellow:  .asciz "yellow on blue\n"
gray:    .asciz "back to normal\n"
.text
efi_main:
    sub   rsp, 40
    call  uefi_init
    mov   rcx, [rip + conout]
    mov   edx, 0x1E
    call  [rcx + OUT_SET_ATTRIBUTE]     # SetAttribute(ConOut, 0x1E)
    lea   rcx, [rip + yellow]
    call  puta
    mov   rcx, [rip + conout]
    mov   edx, EFI_LIGHTGRAY
    call  [rcx + OUT_SET_ATTRIBUTE]
    lea   rcx, [rip + gray]
    call  puta
    xor   eax, eax
    add   rsp, 40
    ret
