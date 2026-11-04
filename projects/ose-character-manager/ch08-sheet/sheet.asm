; sheet.asm - OSE character manager, Chapter 8: the character sheet, generated from data.
; Same output as Checkpoint A, but the name, class, level, and scores are stored as data
; and converted to text by the program.
; Build: make    Run: ./sheet
default rel
global _start

; ---- helper macros (pasted at each use; they become real functions in Chapter 9) ----

; print LABEL, LENGTH: write LENGTH bytes starting at LABEL to standard output
%macro print 2
    mov   eax, 1
    mov   edi, 1
    mov   rsi, %1
    mov   edx, %2
    syscall
%endmacro

; print_num: print the unsigned number in eax as decimal text (clobbers eax, ecx, edx, rsi, rdi)
%macro print_num 0
    mov   rdi, num_end
    mov   ecx, 10
%%digit:
    xor   edx, edx
    div   ecx                           ; eax = eax / 10, edx = digit
    add   dl, '0'
    dec   rdi
    mov   [rdi], dl
    test  eax, eax
    jnz   %%digit
    mov   rsi, rdi                      ; first digit
    mov   rdx, num_end
    sub   rdx, rdi                      ; length
    mov   eax, 1
    mov   edi, 1
    syscall
%endmacro

; print_z LABEL: print a zero-terminated string (finds its length first)
%macro print_z 1
    mov   rsi, %1
    xor   edx, edx
%%scan:
    cmp   byte [rsi + rdx], 0
    je    %%found
    inc   edx
    jmp   %%scan
%%found:
    mov   eax, 1
    mov   edi, 1
    syscall
%endmacro

section .data
title:      db "=== Character Sheet ===", 10
title_len:  equ $ - title
name_label: db "Name:  "
name_label_len: equ $ - name_label
name:       db name_end - name_text     ; length-prefixed string: the first byte is the length
name_text:  db "Brannoc Thistledown"
name_end:
class_label: db "Class: "
class_label_len: equ $ - class_label
class:      db "Fighter", 0             ; zero-terminated string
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

section .bss
num_buf:    resb 12
num_end:

section .text
_start:
    print title, title_len

    print name_label, name_label_len
    movzx edx, byte [name]              ; length byte
    lea   rsi, [name + 1]               ; text after it
    mov   eax, 1
    mov   edi, 1
    syscall
    print newline, 1

    print class_label, class_label_len
    print_z class
    print level_label, level_label_len
    movzx eax, byte [level]
    print_num
    print newline, 1

    print rule, rule_len

    xor   r12d, r12d                    ; r12 = ability index (syscall preserves r12)
.next_ability:
    lea   r13, [names + r12*4]
    print r13, 4                        ; "STR "

    movzx r14d, byte [scores + r12]     ; r14 = score (syscall preserves r14, not rax)
    cmp   r14d, 99
    ja    .bad                          ; our layout has room for 2 digits
    cmp   r14d, 10
    jae   .two_digits
    print space, 1                      ; pad single digits so the columns line up
.two_digits:
    mov   eax, r14d
    print_num

    inc   r12d
    cmp   r12d, 3
    je    .end_row
    cmp   r12d, ABILITY_COUNT
    je    .end_row
    print gap, 3
    jmp   .next_ability
.end_row:
    print newline, 1
    cmp   r12d, ABILITY_COUNT
    jb    .next_ability

    mov   eax, 60
    xor   edi, edi
    syscall
.bad:
    print bad_msg, bad_len
    mov   eax, 60
    mov   edi, 1
    syscall
