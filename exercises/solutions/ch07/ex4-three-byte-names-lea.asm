; abilities.asm - OSE character manager, Chapter 7: six ability scores as an array.
; SIMPLIFIED RULE (this book's own, not the OSE table): 3-8 -> -1, 9-12 -> 0, 13-18 -> +1.
; Prints each ability's modifier using a lookup table indexed by (score - 3).
; Build: make    Run: ./abilities
default rel
global _start

%macro print 2
    mov   eax, 1
    mov   edi, 1
    mov   rsi, %1
    mov   edx, %2
    syscall
%endmacro

section .data
; The abilities, in order. Index names make the code readable.
; (They need a prefix: plain `STR` and `INT` are x86 instruction names, so NASM rejects them.)
ABIL_STR equ 0
ABIL_INT equ 1
ABIL_WIS equ 2
ABIL_DEX equ 3
ABIL_CON equ 4
ABIL_CHA equ 5
ABILITY_COUNT equ 6

scores:   db 10, 12, 14, 9, 15, 11          ; one byte each, indexed by ABIL_STR..ABIL_CHA
names:    db "STR", "INT", "WIS", "DEX", "CON", "CHA"         ; 3 bytes each (scale 3 does not exist)

; modifier_index[score - 3] says which text to show: 0 = "-1", 1 = " 0", 2 = "+1"
MIN_SCORE equ 3
MAX_SCORE equ 18
modifier_index:
    times 6 db 0                            ; scores 3..8
    times 4 db 1                            ; scores 9..12
    times 6 db 2                            ; scores 13..18
modifier_text: db "-1", " 0", "+1"          ; 2 bytes each

label:     db " modifier "
label_len: equ $ - label
newline:   db 10
bad_msg:   db "Score out of range 3..18", 10
bad_len:   equ $ - bad_msg

section .text
_start:
    xor   r12d, r12d                        ; r12 = ability index (syscall preserves r12; it would NOT preserve rcx)
.next:
    movzx eax, byte [scores + r12]          ; eax = scores[i]
    sub   eax, MIN_SCORE                    ; eax = score - 3  (the table index)
    cmp   eax, MAX_SCORE - MIN_SCORE
    ja    .bad_score                        ; bounds check: one unsigned compare catches both < 3 and > 18
    movzx r13d, byte [modifier_index + rax] ; r13 = 0, 1, or 2
    lea   r14, [modifier_text + r13*2]      ; r14 = address of that 2-byte text

    lea   r15, [r12 + r12*2]                ; r15 = r12 * 3  (r12 + 2*r12)
    lea   r15, [names + r15]                ; address of this ability's 3-byte name
    print r15, 3
    print label, label_len
    print r14, 2
    print newline, 1

    inc   r12d
    cmp   r12d, ABILITY_COUNT
    jb    .next

    mov   eax, 60
    xor   edi, edi
    syscall

.bad_score:
    print bad_msg, bad_len
    mov   eax, 60
    mov   edi, 1
    syscall
