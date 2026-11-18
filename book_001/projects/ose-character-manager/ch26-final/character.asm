# character.asm - the OSE character manager, finished (Chapter 26).
#
# A party of tabletop characters kept in memory, driven by one-letter commands read from standard input.
#
#   structure   this file     the menu loop (_start) and the actions on a character, the party, and the undo stack
#               cli.inc       command-line options, usage, error exits           persist.inc   save and load (the file format)
#               debugcheck.inc  invariant checks (DEBUG builds only)
#               ../lib        io, random, character record, heap, vec, files (System V convention: callable from C)
#   data        the party and the undo stack are VECS (growable arrays of 52- and 56-byte records on the heap); `current` is an
#               INDEX into the party, never an address, because a vec's storage moves when it grows
#   rules       a function that works on a character takes a pointer to its record in rdi; no code keeps a record's address
#               across a call that can add one
#   builds      make            character (normal)       make character_debug  (invariant checks before every prompt)
#               CHECKED_OUTPUT  every build: a failed write to standard output ends the program with status 1
#   history     the earlier versions of this file, one per chapter (4 to 17), are the stages in ../ch*; this header replaces
#               the nine layered change notes that the file had grown by Chapter 22
# Try:   printf '8\nq\n' | ./character
.intel_syntax noprefix

.globl _start
.include "io.inc"
.include "random.inc"
.include "character.inc"
.include "vec.inc"                  # (vec.inc includes heap.inc)
.include "party.inc"                # Chapter 16: the party as columns
.include "file.inc"                 # Chapter 21: open, write_all, file_load, file_save (and errno_name)
.include "cli.inc"                  # Chapter 26: options, usage, die, output_failed
.include "index.inc"                # Chapter 17: a hash index on the names (find by name asks it)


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
defstr menu, "\n1) Show character sheet\n2) Edit an ability score\n3) Edit the name\n4) Roll new ability scores (3d6, in order)\n5) Set the random seed (repeatable rolls)\n6) Find a character by name\n7) Add a character\n8) List the party\n9) Choose the current character\nr) Remove a character by name\nu) Undo the last removal\nh) Rest: everyone heals 1 hit point\nd) Danger: everyone takes 1 damage\nt) Party totals\ns) Save the party to a file\nl) Load a party from a file\nx) Name index statistics\nq) Quit\n> "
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
defstr p_find, "Name to find (not case sensitive): "
defstr no_such, "No character has that name.\n"
defstr looked_at, "Looked at "
defstr looked_of, " of "
defstr looked_end, " characters.\n"
defstr grown_a, "(party storage grown to room for "
defstr grown_b, " characters)\n"
defstr added_a, "Added. The party now has "
defstr added_b, " characters.\n"
defstr no_memory, "Out of memory; the character was not added.\n"
defstr startup_fail, "Could not allocate memory for the party.\n"
defstr p_remove, "Name to remove: "
defstr removed_a, "Removed "
defstr removed_b, ". The party now has "
defstr restored_a, "Restored "
defstr nothing_undo, "Nothing to undo.\n"
defstr empty_party, "The party is empty.\n"
defstr rested, "The party rests: everyone with hit points below their maximum heals 1.\n"
defstr hurt, "Everyone takes 1 damage (no one goes below 0).\n"
defstr totals_a, "Party totals - characters: "
defstr totals_b, ", XP: "
defstr totals_c, ", HP: "
defstr p_choose, "Character number: "
defstr now_on, "Now working on "
defstr cur_mark, "  <- current"
defstr dot_space, ". "
defstr lvl_open, " (level "
defstr lvl_close, ")"
defstr p_name, "New name (1-32 characters): "
defstr err_number, "Please type a whole number.\n"
defstr err_from, "Please enter a number from "
defstr err_to, " to "
defstr err_end, ".\n"
defstr err_empty, "A name cannot be empty.\n"
defstr err_long, "That name is longer than 32 characters.\n"
defstr err_char, "Names may use only letters, digits, spaces and punctuation (plain ASCII).\n"

# newchar NAME, class_id, level, hit points, six scores: one filled-in character record. The assembler works out the name's length.
.macro newchar name, class, level, hp, scores:vararg
1:  .long 0                                    # xp
    .word \hp                                  # hp_max
    .word \hp                                  # hp_cur
    .byte 3f - 2f                              # name_len
2:  .ascii "\name"                             # name ...
3:  .fill character.class_id - character.name - (3b - 2b), 1, 0   # ... padded with zeros to NAME_MAX
    .byte \class
    .byte \level
    .byte \scores                              # STR INT WIS DEX CON CHA
    .fill character_size - (. - 1b), 1, 0      # padding at the end of the record
.endm

# The starting party: four records one after another, an ARRAY OF RECORDS (stride character_size).
# This is only a TEMPLATE: at start-up it is copied into heap memory, and the heap copy is the real party.
.equ PARTY_START, 4
.equ UNDO_SIZE, character_size + 4     # a removed character, then the index it was removed from
party_template:
    newchar "Brannoc Thistledown", 0, 1, 8, 10, 12, 14, 9, 15, 11      # class 0 = Fighter
    newchar "Isolde Verrane", 1, 2, 9, 9, 13, 16, 11, 10, 12           # Cleric
    newchar "Pip Underbough", 3, 1, 4, 8, 12, 9, 17, 10, 13            # Thief
    newchar "Zenobar the Grey", 2, 3, 6, 7, 17, 13, 10, 8, 11          # Magic-User

# The record a newly added character starts as (the name is replaced by the one the user types).
new_template:
    newchar "Unnamed", 0, 1, 4, 10, 10, 10, 10, 10, 10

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
party:  .skip party_size            # the party: seven vecs, one per field (a structure of arrays)
cur_rec: .skip character_size + 4   # the WORKING COPY of the current character (gathered by load_current)
undo:   .skip vec_size              # removed characters, most recent last: used as a STACK
current: .skip 4                    # the INDEX of the character options 1-5 work on (an index survives growth)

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

# edit_name(rdi = character*) -> eax = 1 if the name was changed, 0 if input ended first
# Reads a new name; only printable ASCII is accepted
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
    mov   eax, 1                    # result: the name was changed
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
    xor   eax, eax                  # result: nothing was changed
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

# (The search by name is party_find_name in lib/party_functions.inc: it reads the name column only.)

# find_character(): ask for a name, look it up in the party, show the sheet if found
find_character:
    push  rbp
    mov   rbp, rsp
    push  rbx
    push  r12
    sub   rsp, 48                   # a 32-byte line buffer at [rsp]
    say   p_find
    lea   rdi, [rsp]
    mov   esi, offset NAME_MAX
    call  read_line
    cmp   rax, -1
    je    .Lfind_character_cancel
    test  edx, edx
    jnz   .Lfind_character_none     # longer than any name
    test  rax, rax
    jz    .Lfind_character_none     # empty
    mov   rbx, rax
    lea   rdi, [rsp]
    mov   esi, ebx
    call  index_find                # asks the hash index: the lowest row with that name, or -1
    mov   r12d, [rip + party + vec.len] # "looked at": a miss looked at every character, as the linear search of Chapter 16 did ...
    cmp   rax, -1
    je    .Lfind_character_not_found
    lea   r12d, [rax + 1]           # ... and a hit at row i looked at i + 1 (the index really read far fewer: see x)
    mov   rdi, offset party
    mov   esi, eax
    lea   rdx, [rip + cur_rec]
    call  party_get                 # gather the character into the working record
    lea   rdi, [rip + cur_rec]
    call  show_sheet
    jmp   .Lfind_character_report
.Lfind_character_not_found:
    say   no_such
.Lfind_character_report:
    say   looked_at
    mov   edi, r12d
    call  write_num
    say   looked_of
    mov   edi, [rip + party + vec.len]
    call  write_num
    say   looked_end
    jmp   .Lfind_character_out
.Lfind_character_none:
    say   no_such
    jmp   .Lfind_character_out
.Lfind_character_cancel:
    say   cancelled
.Lfind_character_out:
    add   rsp, 48
    pop   r12
    pop   rbx
    pop   rbp
    ret

# add_character(): ask for a name, then add a new character to the party.
# "Validate, then commit" (Chapter 10): the new character is built in a temporary record on the STACK; the party
# is touched only after the name was accepted. vec_push grows the storage when it is full.
add_character:
    push  rbp
    mov   rbp, rsp
    push  rbx
    push  r12
    sub   rsp, 64                   # the temporary record, 52 bytes, at [rsp]
    lea   rdi, [rsp]
    mov   rsi, offset new_template
    mov   ecx, offset character_size
    cld
    rep movsb
    lea   rdi, [rsp]
    call  edit_name
    test  eax, eax
    jz    .Ladd_character_out       # input ended: edit_name already said so
    mov   r12d, [rip + party + vec.cap] # remember the capacity, to notice if the push grows it
    call  index_reserve             # room in the index first, so that nothing can fail after the party has changed
    test  eax, eax
    jz    .Ladd_character_oom
    mov   rdi, offset party
    lea   rsi, [rsp]
    call  party_push                # commit: scatter the finished record into the columns
    test  eax, eax
    jz    .Ladd_character_oom
    mov   esi, [rip + party + vec.len]
    dec   esi                       # the new character's row
    call  index_add_row             # ... and its entry in the index
    mov   eax, [rip + party + vec.cap]
    cmp   eax, r12d
    je    .Ladd_character_added
    say   grown_a
    mov   edi, [rip + party + vec.cap]
    call  write_num
    say   grown_b
.Ladd_character_added:
    say   added_a
    mov   edi, [rip + party + vec.len]
    call  write_num
    say   added_b
    jmp   .Ladd_character_out
.Ladd_character_oom:
    say   no_memory
.Ladd_character_out:
    add   rsp, 64
    pop   r12
    pop   rbx
    pop   rbp
    ret

# list_party(): one line per character; the current one is marked
list_party:
    push  rbx
    push  r12
    push  r13
    push  r14
    xor   r12d, r12d
.Llist_party_row:
    cmp   r12d, [rip + party + vec.len]
    jae   .Llist_party_done
    imul  eax, r12d, NAME_ENTRY
    mov   rbx, [rip + party + party.name + vec.data]
    add   rbx, rax                  # the name column, entry i: a length-prefixed string (no record needed)
    mov   r14, [rip + party + party.level + vec.data]
    lea   edi, [r12 + 1]
    call  write_num
    say   dot_space
    mov   rdi, rbx
    call  write_p
    say   lvl_open
    movzx edi, byte ptr [r14 + r12] # the level column, entry i
    call  write_num
    say   lvl_close
    cmp   r12d, [rip + current]
    jne   .Llist_party_eol
    say   cur_mark
.Llist_party_eol:
    say   nl
    inc   r12d
    jmp   .Llist_party_row
.Llist_party_done:
    pop   r14
    pop   r13
    pop   r12
    pop   rbx
    ret

# load_current() -> rax = address of the working record (cur_rec) holding the current character, or 0 if the party is empty
# GATHER: the record is a COPY. Changing it changes nothing in the party until store_current scatters it back.
load_current:
    sub   rsp, 8
    mov   rdi, offset party
    mov   esi, [rip + current]
    lea   rdx, [rip + cur_rec]
    call  party_get
    test  eax, eax
    jz    .Lload_current_none
    lea   rax, [rip + cur_rec]
    add   rsp, 8
    ret
.Lload_current_none:
    xor   eax, eax
    add   rsp, 8
    ret

# store_current(): SCATTER the working record back over the current character
store_current:
    sub   rsp, 8
    mov   rdi, offset party
    mov   esi, [rip + current]
    lea   rdx, [rip + cur_rec]
    call  party_set
    add   rsp, 8
    ret

# choose_character(): ask for a number 1..length and make that character current
choose_character:
    push  rbx
    mov   eax, [rip + party + vec.len]
    test  eax, eax
    jz    .Lchoose_character_empty
    mov   rdi, offset p_choose
    mov   esi, offset p_choose_len
    mov   edx, 1
    mov   ecx, eax
    call  ask_number
    cmp   rax, -1
    je    .Lchoose_character_cancel
    dec   eax                       # the user counts from 1, the vec from 0
    mov   [rip + current], eax
    say   now_on
    call  load_current
    lea   rdi, [rax + character.name_len]
    call  write_p
    say   period
    jmp   .Lchoose_character_out
.Lchoose_character_empty:
    say   empty_party
    jmp   .Lchoose_character_out
.Lchoose_character_cancel:
    say   cancelled
.Lchoose_character_out:
    pop   rbx
    ret

# remove_character(): ask for a name; take that character out of the party and push it on the undo stack
remove_character:
    push  rbp
    mov   rbp, rsp
    push  rbx
    push  r12
    push  r13
    sub   rsp, 104                  # [rsp] = 32-byte name buffer; [rsp + 32] = an undo entry (56 bytes)
    say   p_remove
    lea   rdi, [rsp]
    mov   esi, offset NAME_MAX
    call  read_line
    cmp   rax, -1
    je    .Lremove_character_cancel
    test  edx, edx
    jnz   .Lremove_character_none
    test  rax, rax
    jz    .Lremove_character_none
    mov   rbx, rax
    lea   rdi, [rsp]
    mov   esi, ebx
    call  index_find
    cmp   rax, -1
    je    .Lremove_character_none
    mov   r12d, eax                 # the index of the character to remove
    mov   rdi, offset party
    mov   esi, r12d
    lea   rdx, [rsp + 32]
    call  party_get                 # gather the character into the undo entry ...
    mov   [rsp + 32 + character_size], r12d     # ... followed by where it came from
    mov   rdi, offset undo
    lea   rsi, [rsp + 32]
    call  vec_push                  # PUSH on the undo stack
    test  rax, rax
    jz    .Lremove_character_oom
    say   removed_a
    lea   rdi, [rsp + 32 + character.name_len]
    call  write_p
    mov   esi, r12d
    call  index_drop_row            # the index: this row's entry goes, and every later row moves down one
    mov   rdi, offset party
    mov   esi, r12d
    call  party_remove              # later characters slide down one place, in every column
    mov   eax, [rip + current]      # keep `current` on the same character, and inside the party
    cmp   eax, r12d
    jbe   .Lremove_character_clamp
    dec   eax                       # the removed character was before the current one
.Lremove_character_clamp:
    mov   ecx, [rip + party + vec.len]
    test  ecx, ecx
    jz    .Lremove_character_zero
    cmp   eax, ecx
    jb    .Lremove_character_store
    lea   eax, [rcx - 1]            # the current one was the last: move to the new last
    jmp   .Lremove_character_store
.Lremove_character_zero:
    xor   eax, eax
.Lremove_character_store:
    mov   [rip + current], eax
    say   removed_b
    mov   edi, [rip + party + vec.len]
    call  write_num
    say   added_b
    jmp   .Lremove_character_out
.Lremove_character_oom:
    say   no_memory
    jmp   .Lremove_character_out
.Lremove_character_none:
    say   no_such
    jmp   .Lremove_character_out
.Lremove_character_cancel:
    say   cancelled
.Lremove_character_out:
    add   rsp, 104
    pop   r13
    pop   r12
    pop   rbx
    pop   rbp
    ret

# undo_remove(): pop the most recently removed character and put it back where it was; it becomes the current one
undo_remove:
    push  rbp
    mov   rbp, rsp
    push  rbx
    sub   rsp, 64                   # an undo entry (56 bytes) at [rsp]
    mov   rdi, offset undo
    lea   rsi, [rsp]
    call  vec_pop                   # POP
    test  eax, eax
    jz    .Lundo_remove_nothing
    mov   ebx, [rsp + character_size]   # the index it was removed from
    cmp   ebx, [rip + party + vec.len]
    jbe   .Lundo_remove_place
    mov   ebx, [rip + party + vec.len] # the party shrank since: put it at the end instead
.Lundo_remove_place:
    call  index_reserve             # room in the index first
    test  eax, eax
    jz    .Lundo_remove_oom
    mov   rdi, offset party
    mov   esi, ebx
    lea   rdx, [rsp]
    call  party_insert              # scatters the record (the first 52 bytes of the entry) into the columns
    test  eax, eax
    jz    .Lundo_remove_oom
    mov   esi, ebx
    call  index_open_row            # the index: later rows moved up one place, and the restored character is entered
    mov   [rip + current], ebx
    say   restored_a
    lea   rdi, [rsp + character.name_len]
    call  write_p
    say   removed_b
    mov   edi, [rip + party + vec.len]
    call  write_num
    say   added_b
    jmp   .Lundo_remove_out
.Lundo_remove_oom:
    say   no_memory
    jmp   .Lundo_remove_out
.Lundo_remove_nothing:
    say   nothing_undo
.Lundo_remove_out:
    add   rsp, 64
    pop   rbx
    pop   rbp
    ret

# rest_party(): every character below their maximum hit points heals 1. One pass over two columns (party_heal_all).
rest_party:
    sub   rsp, 8
    mov   rdi, offset party
    call  party_heal_all
    say   rested
    add   rsp, 8
    ret

# hurt_party(): every character loses 1 hit point, never below 0 (party_hurt_all)
hurt_party:
    sub   rsp, 8
    mov   rdi, offset party
    call  party_hurt_all
    say   hurt
    add   rsp, 8
    ret

# print_totals(): how many characters, their total XP, and their total hit points: one pass over each column needed
print_totals:
    push  rbx
    say   totals_a
    mov   edi, [rip + party + vec.len]
    call  write_num
    say   totals_b
    mov   rdi, offset party
    call  party_total_xp
    mov   edi, eax
    call  write_num
    say   totals_c
    mov   rdi, offset party
    call  party_total_hp
    mov   edi, eax
    call  write_num
    say   slash
    mov   rdi, offset party
    call  party_total_max_hp
    mov   edi, eax
    call  write_num
    say   nl
    pop   rbx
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
.include "persist.inc"             # save_party and load_party (the file format is described inside)
.ifdef DEBUG
.include "debugcheck.inc"           # check_party: invariant checks (built only with --defsym DEBUG=1)
.endif

_start:
    mov   edi, [rsp]                # argc, then argv: the initial stack (Chapter 10)
    lea   rsi, [rsp + 8]
    call  parse_args                # --help, --version, and bad command lines end the program here
    mov   r15, rax                  # r15 = the FILE to load, or 0 (callee-saved: it survives everything below)
    mov   rdi, offset party
    call  party_init
    call  index_init
    mov   rdi, offset undo
    mov   esi, offset UNDO_SIZE
    call  vec_init
    xor   ebx, ebx
.L_start_seed_party:                # copy the starting characters from the template into the vec
    imul  eax, ebx, offset character_size
    lea   rsi, [party_template + rax]
    mov   rdi, offset party
    call  party_push
    test  eax, eax
    jz    .L_start_startup_failed
    mov   esi, ebx
    call  index_add_row
    inc   ebx
    cmp   ebx, offset PARTY_START
    jb    .L_start_seed_party
    jmp   .L_start_seeded
.L_start_startup_failed:
    say   startup_fail
    mov   eax, 60
    mov   edi, 1
    syscall
.L_start_seeded:
    call  rng_seed_system           # real randomness from the kernel
    test  rax, rax
    jz    .L_start_file
    mov   edi, 1                    # no system randomness: fall back to a fixed seed, and say so
    call  rng_seed
    say   no_system_rng
.L_start_file:
    test  r15, r15
    jz    .L_start_main_loop
    mov   rdi, r15                  # a FILE on the command line: load it before the first prompt
    call  load_path
    test  eax, eax
    jnz   .L_start_main_loop
    lea   rdi, [rip + e_load]       # (load_path has already said why, on standard output)
    call  err_z
    mov   rdi, r15
    call  err_z
    lea   rdi, [rip + e_nl]
    call  err_z
    mov   edi, 1
    call  die
.L_start_main_loop:
.ifdef DEBUG
    call  check_party               # a debug build: stop the moment any invariant is false
.endif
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
    cmp   bl, '6'
    je    .L_start_find
    cmp   bl, '7'
    je    .L_start_add
    cmp   bl, '8'
    je    .L_start_list
    cmp   bl, '9'
    je    .L_start_choose
    cmp   bl, 'r'
    je    .L_start_remove
    cmp   bl, 'u'
    je    .L_start_undo
    cmp   bl, 'h'
    je    .L_start_rest
    cmp   bl, 'd'
    je    .L_start_hurt
    cmp   bl, 't'
    je    .L_start_totals
    cmp   bl, 's'
    je    .L_start_save
    cmp   bl, 'l'
    je    .L_start_load
    cmp   bl, 'x'
    je    .L_start_index
    cmp   bl, 'q'
    je    .L_start_quit
    cmp   bl, 'Q'
    je    .L_start_quit
.L_start_unknown:
    say   unknown
    jmp   .L_start_main_loop
.L_start_show:
    call  load_current
    test  rax, rax
    jz    .L_start_party_empty
    mov   rdi, rax
    call  show_sheet
    jmp   .L_start_main_loop
.L_start_edit_score:
    call  load_current
    test  rax, rax
    jz    .L_start_party_empty
    mov   rdi, rax
    call  edit_score
    call  store_current             # scatter the changed working record back into the columns
.ifdef CORRUPT
    call  load_current               # TEST ONLY: plant a bug. Level 0 is not allowed; the invariant check must notice
    mov   byte ptr [rax + character.level], 0
    call  store_current
.endif
.ifdef COLUMNBUG
    lea   rdi, [rip + party + party.hp_cur]   # TEST ONLY: plant a bug. The hp_cur column loses an element, so the columns disagree
    xor   esi, esi
    call  vec_pop
.endif
    jmp   .L_start_main_loop
.L_start_edit_name:
    call  load_current
    test  rax, rax
    jz    .L_start_party_empty
    mov   r12, rax                  # the working record
    lea   rdi, [r12 + character.name]
    movzx esi, byte ptr [r12 + character.name_len]
    call  hash_fnv1a_fold
    mov   r13d, eax                 # the hash of the OLD name
    mov   rdi, r12
    call  edit_name
    mov   r14d, eax                 # 1 if the name was changed
    call  store_current             # scatter the changed working record back into the columns
    test  r14d, r14d
    jz    .L_start_main_loop
    mov   rdi, offset index         # the name changed: its entry in the index must change too
    mov   esi, r13d
    mov   edx, [rip + current]
    call  hmap_remove
    mov   esi, [rip + current]
    call  index_add_row             # (the entry just removed made room, so this cannot run out of memory)
    jmp   .L_start_main_loop
.L_start_roll:
    call  load_current
    test  rax, rax
    jz    .L_start_party_empty
    mov   rdi, rax
    call  roll_scores
    call  store_current             # scatter the changed working record back into the columns
    jmp   .L_start_main_loop
.L_start_seed:
    call  set_seed
    jmp   .L_start_main_loop
.L_start_find:
    call  find_character
    jmp   .L_start_main_loop
.L_start_add:
    call  add_character
    jmp   .L_start_main_loop
.L_start_list:
    call  list_party
    jmp   .L_start_main_loop
.L_start_choose:
    call  choose_character
    jmp   .L_start_main_loop
.L_start_remove:
    call  remove_character
    jmp   .L_start_main_loop
.L_start_undo:
    call  undo_remove
    jmp   .L_start_main_loop
.L_start_rest:
    call  rest_party
    jmp   .L_start_main_loop
.L_start_hurt:
    call  hurt_party
    jmp   .L_start_main_loop
.L_start_totals:
    call  print_totals
    jmp   .L_start_main_loop
.L_start_save:
    call  save_party
    jmp   .L_start_main_loop
.L_start_load:
    call  load_party
    jmp   .L_start_main_loop
.L_start_index:
    call  index_stats
    jmp   .L_start_main_loop
.L_start_party_empty:
    say   empty_party
    jmp   .L_start_main_loop
.L_start_quit:
    mov   rdi, offset party         # give the storage back (the system would anyway at exit; tidy habits matter)
    call  party_free
    mov   rdi, offset index
    call  hmap_free
    mov   rdi, offset undo
    call  vec_free
    say   bye
    mov   eax, 60
    xor   edi, edi
    syscall
