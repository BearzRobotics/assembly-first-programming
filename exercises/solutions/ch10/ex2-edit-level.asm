; character.asm - OSE character manager, CHECKPOINT B:
;   an interactive menu, ability modifiers, and validated input.
; SIMPLIFIED RULE (this book's own, not the OSE table): 3-8 -> -1, 9-12 -> 0, 13-18 -> +1.
; Build: make    Run: ./character
; Try:   printf '2\n3\n17\n1\nq\n' | ./character
default rel
global _start
%include "io.inc"

NAME_MAX      equ 32                ; longest name, in bytes
ABILITY_COUNT equ 6

section .data
defstr title,        "=== Character Sheet ===", 10
defstr name_label,   "Name:  "
defstr class_label,  "Class: "
defstr level_label,  "    Level: "
defstr rule,         "-----------------------", 10
defstr nl,           10
defstr space,        " "
defstr mid,          "  (mod "
defstr close,        ")", 10
defstr menu,         10, "1) Show character sheet", 10, "2) Edit an ability score", 10, "3) Edit the name", 10, "4) Edit the level", 10, "q) Quit", 10, "> "
defstr unknown,      "Unknown choice.", 10
defstr bye,          "Goodbye.", 10
defstr updated,      "Updated.", 10
defstr cancelled,    "Input ended; nothing changed.", 10
defstr p_ability,    "Ability (1=STR 2=INT 3=WIS 4=DEX 5=CON 6=CHA): "
defstr p_score,      "New score (3-18): "
defstr p_level,      "New level (1-14): "
defstr p_name,       "New name (1-32 characters): "
defstr err_number,   "Please type a whole number.", 10
defstr err_from,     "Please enter a number from "
defstr err_to,       " to "
defstr err_end,      ".", 10
defstr err_empty,    "A name cannot be empty.", 10
defstr err_long,     "That name is longer than 32 characters.", 10
defstr err_char,     "Names may use only letters, digits, spaces and punctuation (plain ASCII).", 10

; The character. The name is length-prefixed: 1 length byte + up to NAME_MAX bytes of text.
name:   db name_end - name_text
name_text: db "Brannoc Thistledown"
name_end:
        times 1 + NAME_MAX - ($ - name) db 0
class:  db "Fighter", 0
level:  db 1
scores: db 10, 12, 14, 9, 15, 11            ; STR INT WIS DEX CON CHA
names4: db "STR ", "INT ", "WIS ", "DEX ", "CON ", "CHA "
mod_text: db "-1", " 0", "+1"               ; modifier -1, 0, +1  ->  index 0, 1, 2

section .bss
choice: resb 16

section .text

; modifier(edi = score) -> eax = -1, 0, or +1   (the simplified rule)
modifier:
    xor   eax, eax
    cmp   edi, 13
    jae   .high
    cmp   edi, 9
    jae   .done
    mov   eax, -1
    ret
.high:
    mov   eax, 1
.done:
    ret

; show_sheet(): print the whole character sheet
show_sheet:
    push  r12
    push  r13
    sub   rsp, 8                    ; alignment
    say   title
    say   name_label
    mov   rdi, name
    call  write_p
    say   nl
    say   class_label
    mov   rdi, class
    call  write_z
    say   level_label
    movzx edi, byte [level]
    call  write_num
    say   nl
    say   rule
    xor   r12d, r12d
.row:
    lea   rdi, [names4 + r12*4]
    mov   esi, 4
    call  write_buf
    movzx r13d, byte [scores + r12]
    cmp   r13d, 10
    jae   .two_digits
    say   space
.two_digits:
    mov   edi, r13d
    call  write_num
    say   mid
    mov   edi, r13d
    call  modifier
    add   eax, 1                    ; -1,0,+1 -> 0,1,2
    lea   rdi, [mod_text + rax*2]
    mov   esi, 2
    call  write_buf
    say   close
    inc   r12d
    cmp   r12d, ABILITY_COUNT
    jb    .row
    add   rsp, 8
    pop   r13
    pop   r12
    ret

; ask_number(rdi = prompt, rsi = prompt length, edx = min, ecx = max) -> rax = value, or -1 at end of input
; Keeps asking until the user types a whole number in [min, max].
ask_number:
    push  rbp
    mov   rbp, rsp
    push  rbx
    push  r12
    push  r13
    push  r14
    sub   rsp, 48                   ; a 32-byte line buffer at [rsp], plus alignment
    mov   r13, rdi                  ; prompt
    mov   r14, rsi                  ; prompt length
    mov   ebx, edx                  ; min
    mov   r12d, ecx                 ; max
.ask:
    mov   rdi, r13
    mov   rsi, r14
    call  write_buf
    lea   rdi, [rsp]
    mov   esi, 32
    call  read_line
    cmp   rax, -1
    je    .eof
    test  edx, edx
    jnz   .not_number               ; a line longer than 32 bytes cannot be a valid number
    lea   rdi, [rsp]
    mov   rsi, rax
    call  parse_uint
    test  edx, edx
    jnz   .not_number
    cmp   eax, ebx
    jb    .range
    cmp   eax, r12d
    ja    .range
    jmp   .out                      ; valid: the value is in eax (and rax)
.not_number:
    say   err_number
    jmp   .ask
.range:
    say   err_from
    mov   edi, ebx
    call  write_num
    say   err_to
    mov   edi, r12d
    call  write_num
    say   err_end
    jmp   .ask
.eof:
    mov   rax, -1
.out:
    add   rsp, 48
    pop   r14
    pop   r13
    pop   r12
    pop   rbx
    pop   rbp
    ret

; edit_score(): choose an ability, then give it a new score
edit_score:
    push  r12
    mov   rdi, p_ability
    mov   esi, p_ability_len
    mov   edx, 1
    mov   ecx, ABILITY_COUNT
    call  ask_number
    cmp   rax, -1
    je    .cancel
    mov   r12d, eax                 ; ability number 1..6
    mov   rdi, p_score
    mov   esi, p_score_len
    mov   edx, 3
    mov   ecx, 18
    call  ask_number
    cmp   rax, -1
    je    .cancel
    mov   [scores + r12 - 1], al    ; r12 is 1..6 because ask_number guarantees the range
    say   updated
    pop   r12
    ret
.cancel:
    say   cancelled
    pop   r12
    ret

; edit_name(): read a new name; only printable ASCII is accepted (UTF-8 handling is out of scope here)
edit_name:
    push  rbp
    mov   rbp, rsp
    push  rbx
    sub   rsp, 40                   ; a 32-byte line buffer at [rsp]; keeps rsp aligned
.ask:
    say   p_name
    lea   rdi, [rsp]
    mov   esi, NAME_MAX
    call  read_line
    cmp   rax, -1
    je    .cancel
    test  edx, edx
    jnz   .too_long
    test  rax, rax
    jz    .empty
    mov   rbx, rax                  ; length
    xor   ecx, ecx
.check:
    movzx edx, byte [rsp + rcx]
    sub   edx, 32                   ; printable ASCII is 32..126, so edx must be 0..94
    cmp   edx, 94
    ja    .bad_char
    inc   ecx
    cmp   rcx, rbx
    jb    .check
    mov   [name], bl                ; only now is the real name changed
    xor   ecx, ecx
.copy:
    mov   al, [rsp + rcx]
    mov   [name + 1 + rcx], al
    inc   ecx
    cmp   rcx, rbx
    jb    .copy
    say   updated
    jmp   .out
.empty:
    say   err_empty
    jmp   .ask
.too_long:
    say   err_long
    jmp   .ask
.bad_char:
    say   err_char
    jmp   .ask
.cancel:
    say   cancelled
.out:
    add   rsp, 40
    pop   rbx
    pop   rbp
    ret

; edit_level(): ask for a level in 1..14 (an arbitrary limit chosen for this exercise)
edit_level:
    sub   rsp, 8                    ; alignment
    mov   rdi, p_level
    mov   esi, p_level_len
    mov   edx, 1
    mov   ecx, 14
    call  ask_number
    cmp   rax, -1
    je    .cancel
    mov   [level], al
    say   updated
    add   rsp, 8
    ret
.cancel:
    say   cancelled
    add   rsp, 8
    ret

; ---- the main loop (Chapter 6), now with functions and validated input --------------------
_start:
.main_loop:
    say   menu
    mov   rdi, choice
    mov   esi, 16
    call  read_line
    cmp   rax, -1
    je    .quit                     ; end of input
    test  rax, rax
    jz    .unknown                  ; an empty line
    movzx ebx, byte [choice]
    cmp   bl, '1'
    je    .show
    cmp   bl, '2'
    je    .edit_score
    cmp   bl, '3'
    je    .edit_name
    cmp   bl, '4'
    je    .edit_level
    cmp   bl, 'q'
    je    .quit
    cmp   bl, 'Q'
    je    .quit
.unknown:
    say   unknown
    jmp   .main_loop
.show:
    call  show_sheet
    jmp   .main_loop
.edit_score:
    call  edit_score
    jmp   .main_loop
.edit_name:
    call  edit_name
    jmp   .main_loop
.edit_level:
    call  edit_level
    jmp   .main_loop
.quit:
    say   bye
    mov   eax, 60
    xor   edi, edi
    syscall
