; sheet.asm - OSE character manager, Chapter 9: the Chapter 8 sheet, refactored into functions.
; Same output as before. The three pasted macros are now real functions that follow the
; System V AMD64 calling convention:
;   arguments rdi, rsi, rdx, rcx, r8, r9    return value rax
;   caller-saved: rax rcx rdx rsi rdi r8-r11     callee-saved: rbx rbp r12-r15
; Build: make    Run: ./sheet
default rel
global _start

section .data
title:      db "=== Character Sheet ===", 10
title_len:  equ $ - title
name_label: db "Name:  "
name_label_len: equ $ - name_label
name:       db name_end - name_text     ; length-prefixed
name_text:  db "Brannoc Thistledown"
name_end:
class_label: db "Class: "
class_label_len: equ $ - class_label
class:      db "Fighter", 0             ; zero-terminated
level_label: db "    Level: "
level_label_len: equ $ - level_label
level:      db 1
rule:       db "-----------------------", 10
rule_len:   equ $ - rule
newline:    db 10
space:      db " "
gap:        db "   "
bad_msg:    db "Score too large to format", 10
bad_len:    equ $ - bad_msg

ABILITY_COUNT equ 6
scores:     db 10, 12, 14, 9, 15, 11
names:      db "STR ", "INT ", "WIS ", "DEX ", "CON ", "CHA "

section .text

; write_buf(rdi = address, rsi = length) -> rax = bytes written, or -errno
write_buf:
    mov   rdx, rsi                  ; 3rd syscall argument: count
    mov   rsi, rdi                  ; 2nd: address
    mov   edi, 1                    ; 1st: file descriptor 1 (stdout)
    mov   eax, 1                    ; write
    syscall
    ret

; strlen(rdi = zero-terminated string) -> rax = length, not counting the zero
strlen:
    xor   eax, eax
.scan:
    cmp   byte [rdi + rax], 0
    je    .done
    inc   rax
    jmp   .scan
.done:
    ret

; write_z(rdi = zero-terminated string)
write_z:
    push  rdi                       ; rdi is caller-saved: strlen may change it, and we need it after
    call  strlen                    ; (the push also re-aligns rsp to a multiple of 16 for this call)
    pop   rdi
    mov   rsi, rax
    jmp   write_buf                 ; "tail call": write_buf's ret returns straight to our caller

; write_p(rdi = length-prefixed string)
write_p:
    movzx esi, byte [rdi]           ; length
    inc   rdi                       ; text starts after the length byte
    jmp   write_buf

; write_num(edi = unsigned number): print it in decimal
; Uses a 16-byte buffer on the stack as a local variable.
write_num:
    push  rbp                       ; prologue: save the caller's frame pointer,
    mov   rbp, rsp                  ; set up ours,
    sub   rsp, 16                   ; and reserve 16 bytes of locals: [rsp] .. [rsp+15]
    lea   rsi, [rsp + 16]           ; rsi = end of the buffer (we fill it backwards)
    mov   eax, edi
    mov   ecx, 10
.digit:
    xor   edx, edx
    div   ecx                       ; eax = eax / 10, edx = digit
    add   dl, '0'
    dec   rsi
    mov   [rsi], dl
    test  eax, eax
    jnz   .digit                    ; rsi now points at the first digit
    lea   rdx, [rsp + 16]
    sub   rdx, rsi                  ; length = end - start
    mov   rdi, rsi                  ; 1st argument: address
    mov   rsi, rdx                  ; 2nd argument: length
    call  write_buf                 ; rsp is 16-aligned here (entry: 8 mod 16; push rbp: 0; sub 16: 0)
    leave                           ; epilogue: rsp = rbp, pop rbp
    ret

; ---- main program -----------------------------------------------------------
; _start is not a function (nobody called it), so it may use any register it likes.
; It keeps its loop counter in r12 and the score in r14: callee-saved, so the functions it calls
; must give them back unchanged.

_start:
    mov   rdi, title
    mov   esi, title_len
    call  write_buf

    mov   rdi, name_label
    mov   esi, name_label_len
    call  write_buf
    mov   rdi, name
    call  write_p
    mov   rdi, newline
    mov   esi, 1
    call  write_buf

    mov   rdi, class_label
    mov   esi, class_label_len
    call  write_buf
    mov   rdi, class
    call  write_z
    mov   rdi, level_label
    mov   esi, level_label_len
    call  write_buf
    movzx edi, byte [level]
    call  write_num
    mov   rdi, newline
    mov   esi, 1
    call  write_buf

    mov   rdi, rule
    mov   esi, rule_len
    call  write_buf

    xor   r12d, r12d                ; r12 = ability index
.next_ability:
    lea   rdi, [names + r12*4]
    mov   esi, 4
    call  write_buf                 ; "STR "

    movzx r14d, byte [scores + r12] ; r14 = score
    cmp   r14d, 99
    ja    .bad
    cmp   r14d, 10
    jae   .two_digits
    mov   rdi, space
    mov   esi, 1
    call  write_buf                 ; pad single digits
.two_digits:
    mov   edi, r14d
    call  write_num

    inc   r12d
    cmp   r12d, 3
    je    .end_row
    cmp   r12d, ABILITY_COUNT
    je    .end_row
    mov   rdi, gap
    mov   esi, 3
    call  write_buf
    jmp   .next_ability
.end_row:
    mov   rdi, newline
    mov   esi, 1
    call  write_buf
    cmp   r12d, ABILITY_COUNT
    jb    .next_ability

    mov   eax, 60
    xor   edi, edi
    syscall
.bad:
    mov   rdi, bad_msg
    mov   esi, bad_len
    call  write_buf
    mov   eax, 60
    mov   edi, 1
    syscall
