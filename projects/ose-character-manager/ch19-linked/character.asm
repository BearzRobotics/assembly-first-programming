# character.asm - OSE character manager, Chapter 19: the same program, now built from SEPARATE OBJECT FILES.
# The helper functions are no longer pasted in with .include: they live in io.asm and random.asm, which are
# assembled on their own and LINKED with this file. This file only DECLARES the names it borrows (extern).
# (Behavior unchanged: the tests are the same as before.)  Earlier header follows.
# character.asm - OSE character manager, Chapter 12: the same program, built around a RECORD.
# (Based on Checkpoint C.) The character is one record (see lib/character.inc) and every function
# that works on a character receives a POINTER to it in rdi. Behavior: unchanged (see the tests).
# Earlier header follows.
# character.asm - OSE character manager, CHECKPOINT C:
#   Checkpoint B (menu, modifiers, validated input) plus dice: roll 3d6 ability scores, in order,
#   with a random generator seeded from the system (or from a number you choose, for repeatable runs).
# SIMPLIFIED RULE (this book's own, not the OSE table): 3-8 -> -1, 9-12 -> 0, 13-18 -> +1.
# Build: make    Run: ./character
# Try:   printf '2\n3\n17\n1\nq\n' | ./character
.intel_syntax noprefix

.globl _start
.include "macros.inc"               # text macros (defstr, say): these must still be pasted in
.include "character.inc"            # the record layout: like a C header file, shared by every file that uses it

# Functions defined in OTHER files (io.o and random.o). The linker will fill in their addresses.
.extern write_buf
.extern write_z
.extern write_p
.extern write_num
.extern read_line
.extern parse_uint
.extern rng_seed_system
.extern rng_seed
.extern roll_dice


.data
defstr title, "=== Character Sheet ===\n"
defstr name_label, "Name:  "
defstr class_label, "Class: "
defstr level_label, "    Level: "
defstr hp_label, "HP: "
defstr slash, "/"
defstr xp_label, "   XP: "
defstr rule, "-----------------------\n"
defstr nl, "\n"
defstr space, " "
defstr mid, "  (mod "
defstr close, ")\n"
defstr menu, "\n1) Show character sheet\n2) Edit an ability score\n3) Edit the name\n4) Roll new ability scores (3d6, in order)\n5) Set the random seed (repeatable rolls)\nq) Quit\n> "
defstr unknown, "Unknown choice.\n"
defstr bye, "Goodbye.\n"
defstr updated, "Updated.\n"
defstr cancelled, "Input ended; nothing changed.\n"
defstr p_ability, "Ability (1=STR 2=INT 3=WIS 4=DEX 5=CON 6=CHA): "
defstr p_score, "New score (3-18): "
defstr p_seed, "Seed (0-4294967295): "
defstr seed_set, "Seed set to "
defstr period, ".\n"
defstr rolled, "Rolled 3d6 for each ability:\n"
defstr no_system_rng, "Could not read system randomness; using a fixed seed (rolls will repeat).\n"
defstr p_name, "New name (1-32 characters): "
defstr err_number, "Please type a whole number.\n"
defstr err_from, "Please enter a number from "
defstr err_to, " to "
defstr err_end, ".\n"
defstr err_empty, "A name cannot be empty.\n"
defstr err_long, "That name is longer than 32 characters.\n"
defstr err_char, "Names may use only letters, digits, spaces and punctuation (plain ASCII).\n"

# The character: ONE record, filled in field by field (.fill pads each gap with zeros).
hero:
    1:
        .fill character.xp - (. - 1b), 1, 0
        .long 0
        .fill character.hp_max - (. - 1b), 1, 0
        .word 8
        .fill character.hp_cur - (. - 1b), 1, 0
        .word 8
        .fill character.name_len - (. - 1b), 1, 0
        .byte 19 # length of "Brannoc Thistledown"
        .fill character.name - (. - 1b), 1, 0
        .ascii "Brannoc Thistledown"
        .fill character.class_id - (. - 1b), 1, 0
        .byte 0 # 0 = Fighter
        .fill character.level - (. - 1b), 1, 0
        .byte 1
        .fill character.scores - (. - 1b), 1, 0
        .byte 10, 12, 14, 9, 15, 11 # STR INT WIS DEX CON CHA
    .fill character_size - (. - 1b), 1, 0

# Class names: an array of 8-byte POINTERS to zero-terminated strings, indexed by class_id.
class_names: .quad cls_fighter, cls_cleric, cls_magic_user, cls_thief
cls_fighter: .asciz "Fighter"
cls_cleric: .asciz "Cleric"
cls_magic_user: .asciz "Magic-User"
cls_thief: .asciz "Thief"
names4: .ascii "STR "
        .ascii "INT "
        .ascii "WIS "
        .ascii "DEX "
        .ascii "CON "
        .ascii "CHA "
mod_text: .ascii "-1"
          .ascii " 0"
          .ascii "+1"                       # modifier -1, 0, +1  ->  index 0, 1, 2

.bss
choice: .skip 16

.text

# modifier(edi = score) -> eax = -1, 0, or +1   (the simplified rule)
modifier:
    xor   eax, eax
    cmp   edi, 13
    jae   .Lmodifier_high
    cmp   edi, 9
    jae   .Lmodifier_done
    mov   eax, -1
    ret
.Lmodifier_high:
    mov   eax, 1
.Lmodifier_done:
    ret

# show_sheet(rdi = character*): print the whole character sheet
show_sheet:
    push  r12
    push  r13
    push  r14                       # three pushes: rsp is 16-aligned again (entry: 8 mod 16)
    mov   r14, rdi                  # r14 = pointer to the character (callee-saved: survives the calls)
    say   title
    say   name_label
    lea   rdi, [r14 + character.name_len]   # write_p wants the address of the LENGTH byte
    call  write_p
    say   nl
    say   class_label
    movzx eax, byte ptr [r14 + character.class_id]
    mov   rdi, [class_names + rax*8]        # the class's name: load the pointer from the table
    call  write_z
    say   level_label
    movzx edi, byte ptr [r14 + character.level]
    call  write_num
    say   nl
    say   hp_label                  # NEW: hit points and experience, straight from the record's fields
    movzx edi, word ptr [r14 + character.hp_cur]    # "word" = 2 bytes
    call  write_num
    say   slash
    movzx edi, word ptr [r14 + character.hp_max]
    call  write_num
    say   xp_label
    mov   edi, [r14 + character.xp]                 # 4 bytes
    call  write_num
    say   nl
    say   rule
    xor   r12d, r12d
.Lshow_sheet_row:
    lea   rdi, [names4 + r12*4]
    mov   esi, 4
    call  write_buf
    movzx r13d, byte ptr [r14 + character.scores + r12]
    cmp   r13d, 10
    jae   .Lshow_sheet_two_digits
    say   space
.Lshow_sheet_two_digits:
    mov   edi, r13d
    call  write_num
    say   mid
    mov   edi, r13d
    call  modifier
    add   eax, 1                    # -1,0,+1 -> 0,1,2
    lea   rdi, [mod_text + rax*2]
    mov   esi, 2
    call  write_buf
    say   close
    inc   r12d
    cmp   r12d, offset ABILITY_COUNT
    jb    .Lshow_sheet_row
    pop   r14
    pop   r13
    pop   r12
    ret

# ask_number(rdi = prompt, rsi = prompt length, edx = min, ecx = max) -> rax = value, or -1 at end of input
# Keeps asking until the user types a whole number in [min, max].
ask_number:
    push  rbp
    mov   rbp, rsp
    push  rbx
    push  r12
    push  r13
    push  r14
    sub   rsp, 48                   # a 32-byte line buffer at [rsp], plus alignment
    mov   r13, rdi                  # prompt
    mov   r14, rsi                  # prompt length
    mov   ebx, edx                  # min
    mov   r12d, ecx                 # max
.Lask_number_ask:
    mov   rdi, r13
    mov   rsi, r14
    call  write_buf
    lea   rdi, [rsp]
    mov   esi, 32
    call  read_line
    cmp   rax, -1
    je    .Lask_number_eof
    test  edx, edx
    jnz   .Lask_number_not_number   # a line longer than 32 bytes cannot be a valid number
    lea   rdi, [rsp]
    mov   rsi, rax
    call  parse_uint
    test  edx, edx
    jz    .Lask_number_parsed
    cmp   edx, 3
    je    .Lask_number_range        # a whole number, but too big for 32 bits: show the allowed range
    jmp   .Lask_number_not_number
.Lask_number_parsed:
    cmp   eax, ebx
    jb    .Lask_number_range
    cmp   eax, r12d
    ja    .Lask_number_range
    jmp   .Lask_number_out          # valid: the value is in eax (and rax)
.Lask_number_not_number:
    say   err_number
    jmp   .Lask_number_ask
.Lask_number_range:
    say   err_from
    mov   edi, ebx
    call  write_num
    say   err_to
    mov   edi, r12d
    call  write_num
    say   err_end
    jmp   .Lask_number_ask
.Lask_number_eof:
    mov   rax, -1
.Lask_number_out:
    add   rsp, 48
    pop   r14
    pop   r13
    pop   r12
    pop   rbx
    pop   rbp
    ret

# edit_score(rdi = character*): choose an ability, then give it a new score
edit_score:
    push  r12
    push  r13
    sub   rsp, 8                    # alignment (two pushes + 8)
    mov   r13, rdi                  # r13 = the character
    mov   rdi, offset p_ability
    mov   esi, offset p_ability_len
    mov   edx, 1
    mov   ecx, offset ABILITY_COUNT
    call  ask_number
    cmp   rax, -1
    je    .Ledit_score_cancel
    mov   r12d, eax                 # ability number 1..6
    mov   rdi, offset p_score
    mov   esi, offset p_score_len
    mov   edx, 3
    mov   ecx, 18
    call  ask_number
    cmp   rax, -1
    je    .Ledit_score_cancel
    mov   [r13 + character.scores + r12 - 1], al    # r12 is 1..6 because ask_number guarantees the range
    say   updated
    jmp   .Ledit_score_out
.Ledit_score_cancel:
    say   cancelled
.Ledit_score_out:
    add   rsp, 8
    pop   r13
    pop   r12
    ret

# edit_name(rdi = character*): read a new name; only printable ASCII is accepted
edit_name:
    push  rbp
    mov   rbp, rsp
    push  rbx
    push  r12
    sub   rsp, 48                   # a 32-byte line buffer at [rsp]; keeps rsp aligned
    mov   r12, rdi                  # r12 = the character
.Ledit_name_ask:
    say   p_name
    lea   rdi, [rsp]
    mov   esi, offset NAME_MAX
    call  read_line
    cmp   rax, -1
    je    .Ledit_name_cancel
    test  edx, edx
    jnz   .Ledit_name_too_long
    test  rax, rax
    jz    .Ledit_name_empty
    mov   rbx, rax                  # length
    xor   ecx, ecx
.Ledit_name_check:
    movzx edx, byte ptr [rsp + rcx]
    sub   edx, 32                   # printable ASCII is 32..126, so edx must be 0..94
    cmp   edx, 94
    ja    .Ledit_name_bad_char
    inc   ecx
    cmp   rcx, rbx
    jb    .Ledit_name_check
    mov   [r12 + character.name_len], bl    # only now is the real name changed
    xor   ecx, ecx
.Ledit_name_copy:
    mov   al, [rsp + rcx]
    mov   [r12 + character.name + rcx], al
    inc   ecx
    cmp   rcx, rbx
    jb    .Ledit_name_copy
    say   updated
    jmp   .Ledit_name_out
.Ledit_name_empty:
    say   err_empty
    jmp   .Ledit_name_ask
.Ledit_name_too_long:
    say   err_long
    jmp   .Ledit_name_ask
.Ledit_name_bad_char:
    say   err_char
    jmp   .Ledit_name_ask
.Ledit_name_cancel:
    say   cancelled
.Ledit_name_out:
    add   rsp, 48
    pop   r12
    pop   rbx
    pop   rbp
    ret

# roll_scores(rdi = character*): 3d6 for each ability, in order, then show the sheet
roll_scores:
    push  r12
    push  r13
    sub   rsp, 8                    # alignment
    mov   r13, rdi
    say   rolled
    xor   r12d, r12d
.Lroll_scores_next:
    mov   edi, 3
    mov   esi, 6
    call  roll_dice                 # 3..18
    mov   [r13 + character.scores + r12], al
    inc   r12d
    cmp   r12d, offset ABILITY_COUNT
    jb    .Lroll_scores_next
    mov   rdi, r13
    call  show_sheet
    add   rsp, 8
    pop   r13
    pop   r12
    ret

# set_seed(): seed the generator from a number the user chooses
set_seed:
    push  r12
    mov   rdi, offset p_seed
    mov   esi, offset p_seed_len
    xor   edx, edx                  # min 0
    mov   ecx, 0xFFFFFFFF           # max 4294967295
    call  ask_number
    cmp   rax, -1
    je    .Lset_seed_cancel
    mov   r12d, eax                 # keep the seed across the calls below
    mov   edi, r12d
    call  rng_seed
    say   seed_set
    mov   edi, r12d
    call  write_num
    say   period
    pop   r12
    ret
.Lset_seed_cancel:
    say   cancelled
    pop   r12
    ret

# ---- the main loop (Chapter 6), now with functions and validated input --------------------
_start:
    call  rng_seed_system           # real randomness from the kernel
    test  rax, rax
    jz    .L_start_main_loop
    mov   edi, 1                    # no system randomness: fall back to a fixed seed, and say so
    call  rng_seed
    say   no_system_rng
.L_start_main_loop:
    say   menu
    mov   rdi, offset choice
    mov   esi, 16
    call  read_line
    cmp   rax, -1
    je    .L_start_quit             # end of input
    test  rax, rax
    jz    .L_start_unknown          # an empty line
    movzx ebx, byte ptr [rip + choice]
    cmp   bl, '1'
    je    .L_start_show
    cmp   bl, '2'
    je    .L_start_edit_score
    cmp   bl, '3'
    je    .L_start_edit_name
    cmp   bl, '4'
    je    .L_start_roll
    cmp   bl, '5'
    je    .L_start_seed
    cmp   bl, 'q'
    je    .L_start_quit
    cmp   bl, 'Q'
    je    .L_start_quit
.L_start_unknown:
    say   unknown
    jmp   .L_start_main_loop
.L_start_show:
    mov   rdi, offset hero
    call  show_sheet
    jmp   .L_start_main_loop
.L_start_edit_score:
    mov   rdi, offset hero
    call  edit_score
    jmp   .L_start_main_loop
.L_start_edit_name:
    mov   rdi, offset hero
    call  edit_name
    jmp   .L_start_main_loop
.L_start_roll:
    mov   rdi, offset hero
    call  roll_scores
    jmp   .L_start_main_loop
.L_start_seed:
    call  set_seed
    jmp   .L_start_main_loop
.L_start_quit:
    say   bye
    mov   eax, 60
    xor   edi, edi
    syscall
