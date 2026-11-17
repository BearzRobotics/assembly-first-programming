# Exercise 2 (Chapter 28): read the clock with RuntimeServices->GetTime and print it as  Date: 2026-11-16 23:59:01
# GetTime(EFI_TIME *time, EFI_TIME_CAPABILITIES *caps): caps may be NULL. EFI_TIME is 16 bytes:
#   Year (UINT16) at 0, Month (UINT8) at 2, Day at 3, Hour at 4, Minute at 5, Second at 6, Pad1 at 7, Nanosecond (UINT32) at 8,
#   TimeZone (INT16) at 12, Daylight (UINT8) at 14, Pad2 at 15.
.intel_syntax noprefix
.include "uefi.inc"
.globl efi_main
.data
t_date:  .asciz "Date: "
t_dash:  .asciz "-"
t_sp:    .asciz " "
t_colon: .asciz ":"
t_nl:    .asciz "\n"
t_fail:  .asciz "GetTime failed\n"
.text
efi_main:
    push  rbx
    sub   rsp, 64                   # entry 8, one push: a multiple of 16; 32 shadow + the 16-byte EFI_TIME at rsp + 32
    call  uefi_init
    lea   rcx, [rsp + 32]
    xor   edx, edx                  # no capabilities wanted
    mov   rax, [rip + rt]
    call  [rax + RT_GET_TIME]
    test  rax, rax
    jnz   .Lfail
    lea   rcx, [rip + t_date]
    call  puta
    movzx ecx, word ptr [rsp + 32]
    call  put_dec
    lea   rcx, [rip + t_dash]
    call  puta
    movzx ecx, byte ptr [rsp + 34]
    call  put_dec2
    lea   rcx, [rip + t_dash]
    call  puta
    movzx ecx, byte ptr [rsp + 35]
    call  put_dec2
    lea   rcx, [rip + t_sp]
    call  puta
    movzx ecx, byte ptr [rsp + 36]
    call  put_dec2
    lea   rcx, [rip + t_colon]
    call  puta
    movzx ecx, byte ptr [rsp + 37]
    call  put_dec2
    lea   rcx, [rip + t_colon]
    call  puta
    movzx ecx, byte ptr [rsp + 38]
    call  put_dec2
    lea   rcx, [rip + t_nl]
    call  puta
    xor   eax, eax
    jmp   .Lout
.Lfail:
    lea   rcx, [rip + t_fail]
    call  puta
    mov   eax, 1
.Lout:
    add   rsp, 64
    pop   rbx
    ret
