# Documentation exercise 3 (Chapter 28): the first field of every UEFI table is an EFI_TABLE_HEADER { UINT64 Signature; UINT32 Revision;
# UINT32 HeaderSize; UINT32 CRC32; UINT32 Reserved; } (24 bytes). The specification gives the System Table's signature as the 64-bit value
# 0x5453595320494249. Printed as eight bytes of text, what does it say? (Little-endian: the lowest byte comes first.)
.intel_syntax noprefix
.include "uefi.inc"
.globl efi_main
.data
t_a:     .asciz "signature as text: "
t_b:     .asciz "\nsignature as a number: "
t_c:     .asciz "\nheader size: "
t_nl:    .asciz "\n"
.section .bss,"bw"
sigtext: .zero 16
.text
efi_main:
    push  rbx
    sub   rsp, 32
    call  uefi_init
    mov   rbx, [rip + systab]
    mov   rax, [rbx]                # Hdr.Signature
    lea   rcx, [rip + sigtext]
    mov   [rcx], rax
    mov   byte ptr [rcx + 8], 0
    lea   rcx, [rip + t_a]
    call  puta
    lea   rcx, [rip + sigtext]
    call  puta
    lea   rcx, [rip + t_b]
    call  puta
    mov   rcx, [rbx]
    call  put_hex
    lea   rcx, [rip + t_c]
    call  puta
    mov   ecx, [rbx + 12]           # Hdr.HeaderSize
    call  put_dec
    lea   rcx, [rip + t_nl]
    call  puta
    xor   eax, eax
    add   rsp, 32
    pop   rbx
    ret
