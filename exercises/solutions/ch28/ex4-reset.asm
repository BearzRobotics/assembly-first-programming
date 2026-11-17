# Exercise 4 (Chapter 28): leave through ResetSystem(EfiResetCold) instead of EfiResetShutdown. A cold reset restarts the machine from
# the beginning, as if the power button had been pressed twice; QEMU's -no-reboot turns "the guest asked for a reboot" into "exit".
.intel_syntax noprefix
.include "uefi.inc"
.globl efi_main
.data
t_msg:   .asciz "about to reset (cold)\n"
.text
efi_main:
    sub   rsp, 40
    call  uefi_init
    lea   rcx, [rip + t_msg]
    call  puta
    mov   ecx, RESET_COLD           # ResetSystem(ResetType, ResetStatus, DataSize, ResetData)
    xor   edx, edx
    xor   r8d, r8d
    xor   r9d, r9d
    mov   rax, [rip + rt]
    call  [rax + RT_RESET_SYSTEM]
    xor   eax, eax
    add   rsp, 40
    ret
