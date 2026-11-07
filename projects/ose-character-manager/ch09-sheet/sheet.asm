# sheet.asm - OSE character manager, Chapter 9: the Chapter 8 sheet, refactored into functions.
# Same output as before. The three pasted macros are now real functions that follow the
# System V AMD64 calling convention:
#   arguments rdi, rsi, rdx, rcx, r8, r9    return value rax
#   caller-saved: rax rcx rdx rsi rdi r8-r11     callee-saved: rbx rbp r12-r15
# Build: make    Run: ./sheet
.intel_syntax noprefix

.globl _start

.data
title:  .ascii "=== Character Sheet ===\n"
.equ title_len, . - title
name_label: .ascii "Name:  "
.equ name_label_len, . - name_label
name:   .byte name_end - name_text      # length-prefixed
name_text: .ascii "Brannoc Thistledown"
name_end:
class_label: .ascii "Class: "
.equ class_label_len, . - class_label
class:  .asciz "Fighter"                # zero-terminated
level_label: .ascii "    Level: "
.equ level_label_len, . - level_label
level:  .byte 1
rule:   .ascii "-----------------------\n"
.equ rule_len, . - rule
newline: .byte 10
space:  .ascii " "
gap:    .ascii "   "
bad_msg: .ascii "Score too large to format\n"
.equ bad_len, . - bad_msg

.equ ABILITY_COUNT, 6
scores: .byte 10, 12, 14, 9, 15, 11
names:  .ascii "STR "
        .ascii "INT "
        .ascii "WIS "
        .ascii "DEX "
        .ascii "CON "
        .ascii "CHA "

.text

# write_buf(rdi = address, rsi = length) -> rax = bytes written, or -errno
write_buf:
    mov   rdx, rsi                  # 3rd syscall argument: count
    mov   rsi, rdi                  # 2nd: address
    mov   edi, 1                    # 1st: file descriptor 1 (stdout)
    mov   eax, 1                    # write
    syscall
    ret

# strlen(rdi = zero-terminated string) -> rax = length, not counting the zero
strlen:
    xor   eax, eax
.Lstrlen_scan:
    cmp   byte ptr [rdi + rax], 0
    je    .Lstrlen_done
    inc   rax
    jmp   .Lstrlen_scan
.Lstrlen_done:
    ret

# write_z(rdi = zero-terminated string)
write_z:
    push  rdi                       # rdi is caller-saved: strlen may change it, and we need it after
    call  strlen                    # (the push also re-aligns rsp to a multiple of 16 for this call)
    pop   rdi
    mov   rsi, rax
    jmp   write_buf                 # "tail call": write_buf's ret returns straight to our caller

# write_p(rdi = length-prefixed string)
write_p:
    movzx esi, byte ptr [rdi]       # length
    inc   rdi                       # text starts after the length byte
    jmp   write_buf

# write_num(edi = unsigned number): print it in decimal
# Uses a 16-byte buffer on the stack as a local variable.
write_num:
    push  rbp                       # prologue: save the caller's frame pointer,
    mov   rbp, rsp                  # set up ours,
    sub   rsp, 16                   # and reserve 16 bytes of locals: [rsp] .. [rsp+15]
    lea   rsi, [rsp + 16]           # rsi = end of the buffer (we fill it backwards)
    mov   eax, edi
    mov   ecx, 10
.Lwrite_num_digit:
    xor   edx, edx
    div   ecx                       # eax = eax / 10, edx = digit
    add   dl, '0'
    dec   rsi
    mov   [rsi], dl
    test  eax, eax
    jnz   .Lwrite_num_digit         # rsi now points at the first digit
    lea   rdx, [rsp + 16]
    sub   rdx, rsi                  # length = end - start
    mov   rdi, rsi                  # 1st argument: address
    mov   rsi, rdx                  # 2nd argument: length
    call  write_buf                 # rsp is 16-aligned here (entry: 8 mod 16; push rbp: 0; sub 16: 0)
    leave                           # epilogue: rsp = rbp, pop rbp
    ret

# ---- main program -----------------------------------------------------------
# _start is not a function (nobody called it), so it may use any register it likes.
# It keeps its loop counter in r12 and the score in r14: callee-saved, so the functions it calls
# must give them back unchanged.

_start:
    mov   rdi, offset title
    mov   esi, offset title_len
    call  write_buf

    mov   rdi, offset name_label
    mov   esi, offset name_label_len
    call  write_buf
    mov   rdi, offset name
    call  write_p
    mov   rdi, offset newline
    mov   esi, 1
    call  write_buf

    mov   rdi, offset class_label
    mov   esi, offset class_label_len
    call  write_buf
    mov   rdi, offset class
    call  write_z
    mov   rdi, offset level_label
    mov   esi, offset level_label_len
    call  write_buf
    movzx edi, byte ptr [rip + level]
    call  write_num
    mov   rdi, offset newline
    mov   esi, 1
    call  write_buf

    mov   rdi, offset rule
    mov   esi, offset rule_len
    call  write_buf

    xor   r12d, r12d                # r12 = ability index
.L_start_next_ability:
    lea   rdi, [names + r12*4]
    mov   esi, 4
    call  write_buf                 # "STR "

    movzx r14d, byte ptr [scores + r12] # r14 = score
    cmp   r14d, 99
    ja    .L_start_bad
    cmp   r14d, 10
    jae   .L_start_two_digits
    mov   rdi, offset space
    mov   esi, 1
    call  write_buf                 # pad single digits
.L_start_two_digits:
    mov   edi, r14d
    call  write_num

    inc   r12d
    cmp   r12d, 3
    je    .L_start_end_row
    cmp   r12d, offset ABILITY_COUNT
    je    .L_start_end_row
    mov   rdi, offset gap
    mov   esi, 3
    call  write_buf
    jmp   .L_start_next_ability
.L_start_end_row:
    mov   rdi, offset newline
    mov   esi, 1
    call  write_buf
    cmp   r12d, offset ABILITY_COUNT
    jb    .L_start_next_ability

    mov   eax, 60
    xor   edi, edi
    syscall
.L_start_bad:
    mov   rdi, offset bad_msg
    mov   esi, offset bad_len
    call  write_buf
    mov   eax, 60
    mov   edi, 1
    syscall
