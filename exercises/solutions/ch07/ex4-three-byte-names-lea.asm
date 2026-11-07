# abilities.asm - OSE character manager, Chapter 7: six ability scores as an array.
# SIMPLIFIED RULE (this book's own, not the OSE table): 3-8 -> -1, 9-12 -> 0, 13-18 -> +1.
# Prints each ability's modifier using a lookup table indexed by (score - 3).
# Build: make    Run: ./abilities
.intel_syntax noprefix

.globl _start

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

.data
# The abilities, in order. Index names make the code readable.
# (They need a prefix: plain `STR` and `INT` are x86 instruction names, so the assembler would read them as instructions.)
.equ ABIL_STR, 0
.equ ABIL_INT, 1
.equ ABIL_WIS, 2
.equ ABIL_DEX, 3
.equ ABIL_CON, 4
.equ ABIL_CHA, 5
.equ ABILITY_COUNT, 6

scores: .byte 10, 12, 14, 9, 15, 11         # one byte each, indexed by ABIL_STR..ABIL_CHA
names:  .ascii "STR"
        .ascii "INT"
        .ascii "WIS"
        .ascii "DEX"
        .ascii "CON"
        .ascii "CHA"                                          # 3 bytes each (scale 3 does not exist)

# modifier_index[score - 3] says which text to show: 0 = "-1", 1 = " 0", 2 = "+1"
.equ MIN_SCORE, 3
.equ MAX_SCORE, 18
modifier_index:
    .fill 6, 1, 0                           # scores 3..8
    .fill 4, 1, 1                           # scores 9..12
    .fill 6, 1, 2                           # scores 13..18
modifier_text: .ascii "-1"
               .ascii " 0"
               .ascii "+1"                  # 2 bytes each

label:  .ascii " modifier "
.equ label_len, . - label
newline: .byte 10
.equ newline_len, . - newline
bad_msg: .ascii "Score out of range 3..18\n"
.equ bad_len, . - bad_msg

.text
_start:
    xor   r12d, r12d                        # r12 = ability index (syscall preserves r12; it would NOT preserve rcx)
.L_start_next:
    movzx eax, byte ptr [scores + r12]      # eax = scores[i]
    sub   eax, offset MIN_SCORE             # eax = score - 3  (the table index)
    cmp   eax, MAX_SCORE - MIN_SCORE
    ja    .L_start_bad_score                # bounds check: one unsigned compare catches both < 3 and > 18
    movzx r13d, byte ptr [modifier_index + rax] # r13 = 0, 1, or 2
    lea   r14, [modifier_text + r13*2]      # r14 = address of that 2-byte text

    lea   r15, [r12 + r12*2]                # r15 = r12 * 3  (r12 + 2*r12)
    lea   r15, [names + r15]                # address of this ability's 3-byte name
    print_ptr r15, 3
    print label, label_len
    print_ptr r14, 2
    print newline, newline_len

    inc   r12d
    cmp   r12d, offset ABILITY_COUNT
    jb    .L_start_next

    mov   eax, 60
    xor   edi, edi
    syscall

.L_start_bad_score:
    print bad_msg, bad_len
    mov   eax, 60
    mov   edi, 1
    syscall
