# sheet.asm - OSE character manager, Chapter 8: the character sheet, generated from data.
# Same output as Checkpoint A, but the name, class, level, and scores are stored as data
# and converted to text by the program.
# Build: make    Run: ./sheet
.intel_syntax noprefix

.globl _start

# ---- helper macros (pasted at each use; they become real functions in Chapter 9) ----

# print LABEL, LENGTH: write LENGTH bytes starting at LABEL to standard output
.macro print buf, len
    mov   eax, 1
    mov   edi, 1
    mov   rsi, offset \buf
    mov   edx, offset \len
    syscall
.endm

# print_ptr PTR, COUNT   like print, but the bytes are at the address in a register, and COUNT is a plain number
.macro print_ptr ptr, count
    mov   eax, 1
    mov   edi, 1
    mov   rsi, \ptr
    mov   edx, \count
    syscall
.endm

# print_num: print the unsigned number in eax as decimal text (clobbers eax, ecx, edx, rsi, rdi)
.macro print_num
    mov   rdi, offset num_end
    mov   ecx, 10
.Lprint_num_digit\@:
    xor   edx, edx
    div   ecx                           # eax = eax / 10, edx = digit
    add   dl, '0'
    dec   rdi
    mov   [rdi], dl
    test  eax, eax
    jnz   .Lprint_num_digit\@
    mov   rsi, rdi                      # first digit
    mov   rdx, offset num_end
    sub   rdx, rdi                      # length
    mov   eax, 1
    mov   edi, 1
    syscall
.endm

# print_z LABEL: print a zero-terminated string (finds its length first)
.macro print_z str
    mov   rsi, offset \str
    xor   edx, edx
.Lprint_z_scan\@:
    cmp   byte ptr [rsi + rdx], 0
    je    .Lprint_z_found\@
    inc   edx
    jmp   .Lprint_z_scan\@
.Lprint_z_found\@:
    mov   eax, 1
    mov   edi, 1
    syscall
.endm

.data
title:  .ascii "=== Character Sheet ===\n"
.equ title_len, . - title
name_label: .ascii "Name:  "
.equ name_label_len, . - name_label
name:   .byte name_end - name_text      # length-prefixed string: the first byte is the length
name_text: .ascii "Brannoc Thistledown"
name_end:
class_label: .ascii "Class: "
.equ class_label_len, . - class_label
class:  .asciz "Fighter"                # zero-terminated string
level_label: .ascii "    Level: "
.equ level_label_len, . - level_label
level:  .byte 1
rule:   .ascii "-----------------------\n"
.equ rule_len, . - rule
newline: .byte 10
.equ newline_len, . - newline
space:  .ascii " "
.equ space_len, . - space
gap:    .ascii "   "
.equ gap_len, . - gap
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

.bss
num_buf: .skip 12
num_end:

.text
_start:
    print title, title_len

    print name_label, name_label_len
    movzx edx, byte ptr [rip + name]    # length byte
    lea   rsi, [rip + name + 1]         # text after it
    mov   eax, 1
    mov   edi, 1
    syscall
    print newline, newline_len

    print class_label, class_label_len
    print_z class
    print level_label, level_label_len
    movzx eax, byte ptr [rip + level]
    print_num
    print newline, newline_len

    print rule, rule_len

    xor   r12d, r12d                    # r12 = ability index (syscall preserves r12)
.L_start_next_ability:
    lea   r13, [names + r12*4]
    print_ptr r13, 4                        # "STR "

    movzx r14d, byte ptr [scores + r12] # r14 = score (syscall preserves r14, not rax)
    cmp   r14d, 99
    ja    .L_start_bad                  # our layout has room for 2 digits
    cmp   r14d, 10
    jae   .L_start_two_digits
    print space, space_len                      # pad single digits so the columns line up
.L_start_two_digits:
    mov   eax, r14d
    print_num

    inc   r12d
    cmp   r12d, 3
    je    .L_start_end_row
    cmp   r12d, offset ABILITY_COUNT
    je    .L_start_end_row
    print gap, gap_len
    jmp   .L_start_next_ability
.L_start_end_row:
    print newline, newline_len
    cmp   r12d, offset ABILITY_COUNT
    jb    .L_start_next_ability

    mov   eax, 60
    xor   edi, edi
    syscall
.L_start_bad:
    print bad_msg, bad_len
    mov   eax, 60
    mov   edi, 1
    syscall
