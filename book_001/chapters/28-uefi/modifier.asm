# modifier.asm - the OSE ability-modifier rule (3-8: -1, 9-12: 0, 13-18: +1) as a UEFI application: Chapter 27's boot_modifier, but
# running on top of firmware instead of on bare hardware. Type a score, press Enter, read the modifier. q quits.
# Build: make modifier.efi      Run: make run-modifier
.intel_syntax noprefix
.include "uefi.inc"
.globl efi_main

.data
title:   .asciz "OSE ability modifier - UEFI edition\n"
prompt:  .asciz "Score (3-18, q quits): "
result:  .asciz "Modifier: "
minus:   .asciz "-1\n"
zero:    .asciz "0\n"
plus:    .asciz "+1\n"
bad:     .asciz "Score must be 3 to 18.\n"
bye:     .asciz "Bye.\n"
erase:   .asciz "\b \b"             # back, overwrite with a space, back again

.text
# read_number() -> eax = the number typed (0 to 99), -1 for an empty line, -2 if the first key was q.
# Keys that are not digits are ignored, a third digit is ignored, Backspace removes the last digit, Enter ends the line.
# Changes: rax, rcx, rdx, r8-r11 (rbx and rsi are saved: the callee-saved registers of the Microsoft convention).
read_number:
    push  rbx
    push  rsi
    sub   rsp, 40                   # entry 8 mod 16, two pushes: 8 mod 16, 40 more: a multiple of 16
    xor   ebx, ebx                  # the number so far
    xor   esi, esi                  # how many digits
.Lkey:
    call  wait_key
    test  eax, eax
    jnz   .Lhas_char
    cmp   edx, 8                    # no character: scan code 8 is the terminal's Backspace key ("Delete" in UEFI's names)
    je    .Lbackspace
    jmp   .Lkey                     # any other key without a character (an arrow, F1...): ignore it
.Lhas_char:
    cmp   eax, 13                   # Enter: the console gives CR (13), not LF
    je    .Lenter
    cmp   eax, 8                    # Backspace
    je    .Lbackspace
    cmp   eax, 'q'
    jne   .Lnot_q
    test  esi, esi
    jnz   .Lkey
    mov   eax, -2
    jmp   .Lout
.Lnot_q:
    lea   ecx, [rax - '0']
    cmp   ecx, 9
    ja    .Lkey                     # not a digit: ignore it
    cmp   esi, 2
    jae   .Lkey                     # a third digit: ignore it
    imul  ebx, ebx, 10
    add   ebx, ecx
    inc   esi
    lea   ecx, [rcx + '0']
    call  put_char                  # echo it
    jmp   .Lkey
.Lbackspace:
    test  esi, esi
    jz    .Lkey
    dec   esi
    mov   eax, ebx                  # number = number / 10
    xor   edx, edx
    mov   ecx, 10
    div   ecx
    mov   ebx, eax
    lea   rcx, [rip + erase]
    call  puta
    jmp   .Lkey
.Lenter:
    lea   rcx, [rip + .Lcrlf]
    call  puta
    mov   eax, -1
    test  esi, esi
    jz    .Lout
    mov   eax, ebx
.Lout:
    add   rsp, 40
    pop   rsi
    pop   rbx
    ret
.Lcrlf: .asciz "\n"

efi_main:
    push  rbx
    sub   rsp, 48                   # entry 8 mod 16, one push: a multiple of 16, then 48 more
    call  uefi_init
    lea   rcx, [rip + title]
    call  puta
.Lagain:
    lea   rcx, [rip + prompt]
    call  puta
    call  read_number
    cmp   eax, -2
    je    .Lquit
    cmp   eax, 3
    jl    .Lbad                     # also catches -1 (an empty line)
    cmp   eax, 18
    jg    .Lbad
    mov   ebx, eax
    lea   rcx, [rip + result]
    call  puta
    lea   rcx, [rip + minus]
    cmp   ebx, 8
    jle   .Lshow
    lea   rcx, [rip + zero]
    cmp   ebx, 12
.ifdef MODBUG
    jl    .Lshow                    # the control build: 12 gets +1 instead of 0 (a planted bug that the tests must catch)
.else
    jle   .Lshow
.endif
    lea   rcx, [rip + plus]
.Lshow:
    call  puta
    jmp   .Lagain
.Lbad:
    lea   rcx, [rip + bad]
    call  puta
    jmp   .Lagain
.Lquit:
    lea   rcx, [rip + bye]
    call  puta
    call  power_off
    xor   eax, eax
    add   rsp, 48
    pop   rbx
    ret
