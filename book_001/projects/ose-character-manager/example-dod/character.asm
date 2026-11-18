# character.asm - the OSE character manager, fully data-oriented (the worked solution of Chapter 26's final challenge).
#
# A party of tabletop characters kept in memory, driven by one-letter commands read from standard input.
#
#   structure   this file     the menu loop (_start) and the actions on a character, the party, and the graveyard
#               columns.inc   moving a character between parties, column by column      cli.inc   command-line options
#               persist.inc   save and load (the file format)         debugcheck.inc  invariant checks (DEBUG builds only)
#               index.inc     a hash index on the names (Chapter 17): row numbers only, so it knows nothing of records
#               ../lib        io, random, heap, vec, party (System V convention: callable from C)
#   data        NO CHARACTER RECORD EXISTS. A party is seven vecs, one per field, and a character is an INDEX. The undo stack
#               is a second party (the graveyard) plus one vec of 4-byte indexes (where each removed character came from);
#               the starting characters and the default new character are constant tables in .data. `current` is an index.
#   rules       a function that works on a character takes (party, index) and reads or writes the columns it needs; nothing
#               gathers a character into a record. Every change to the set of characters is made by party_* and cols_*.
#   builds      make            character (normal)       make character_debug  (invariant checks before every prompt)
#               CHECKED_OUTPUT  every build: a failed write to standard output ends the program with status 1
# Try:   printf '8\nq\n' | ./character
.intel_syntax noprefix

.globl _start
.include "io.inc"
.include "random.inc"
.include "character.inc"
.include "vec.inc"                  # (vec.inc includes heap.inc)
.include "party.inc"                # Chapter 16: the party as columns
.include "columns.inc"              # Chapter 26 challenge: moving a character between parties without a record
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

# The starting characters and the default new character are PARTIES whose vecs point at constant tables: one table per column.
# (A vec descriptor is: pointer, length, capacity, element size; see lib/vec_functions.inc.) They are only ever read.
.macro svec data, count, elem
    .quad \data
    .long \count, \count, \elem, 0
.endm
.macro nm text                                  # a name column element: the length byte, the text, zero padding to NAME_ENTRY
    .byte 2f - 1f
1:  .ascii "\text"
2:  .fill NAME_ENTRY - 1 - (2b - 1b), 1, 0
.endm
.equ PARTY_START, 4
seed_party:                                     # Brannoc, Isolde, Pip, Zenobar
    svec seed_xp, 4, 4
    svec seed_hp, 4, 2                          # hp_max
    svec seed_hp, 4, 2                          # hp_cur: the same table (they start equal)
    svec seed_name, 4, NAME_ENTRY
    svec seed_class, 4, 1
    svec seed_level, 4, 1
    svec seed_scores, 4, ABILITY_COUNT
seed_xp:     .long 0, 0, 0, 0
seed_hp:     .word 8, 9, 4, 6
seed_name:   nm "Brannoc Thistledown"
             nm "Isolde Verrane"
             nm "Pip Underbough"
             nm "Zenobar the Grey"
seed_class:  .byte 0, 1, 3, 2                   # Fighter, Cleric, Thief, Magic-User
seed_level:  .byte 1, 2, 1, 3
seed_scores: .byte 10, 12, 14, 9, 15, 11
             .byte 9, 13, 16, 11, 10, 12
             .byte 8, 12, 9, 17, 10, 13
             .byte 7, 17, 13, 10, 8, 11
default_party:                                  # the character a newly added one starts as (its name is replaced)
    svec default_xp, 1, 4
    svec default_hp, 1, 2
    svec default_hp, 1, 2
    svec default_name, 1, NAME_ENTRY
    svec default_class, 1, 1
    svec default_level, 1, 1
    svec default_scores, 1, ABILITY_COUNT
default_xp:     .long 0
default_hp:     .word 4
default_name:   nm "Unnamed"
default_class:  .byte 0
default_level:  .byte 1
default_scores: .byte 10, 10, 10, 10, 10, 10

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
grave:  .skip party_size            # removed characters, most recent last, as columns: the undo stack
grave_from: .skip vec_size          # for each one in the graveyard, the index it was removed from (4 bytes each)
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

# elem col: rax = the address of character r13d's element in column `col` of the party r12 (clobbers rdi, rsi, rdx, rcx)
.macro elem col
    mov   rdi, r12
    mov   esi, offset \col
    mov   edx, r13d
    call  elem_ptr
.endm

# show_sheet(rdi = party*, esi = index): print the whole character sheet, reading each column once
show_sheet:
    push  r12
    push  r13
    push  r14
    push  r15
    push  rbx
    mov   r12, rdi
    mov   r13d, esi
    say   title
    say   name_label
    elem  party.name
    mov   rdi, rax                  # the name column's element IS a length-prefixed string: write_p wants exactly that
    call  write_p
    say   nl
    say   class_label
    elem  party.class
    movzx eax, byte ptr [rax]
    mov   rdi, [class_names + rax*8]        # the class's name: load the pointer from the table
    call  write_z
    say   level_label
    elem  party.level
    movzx edi, byte ptr [rax]
    call  write_num
    say   nl
    say   hp_label
    elem  party.hp_cur
    movzx edi, word ptr [rax]
    call  write_num
    say   slash
    elem  party.hp_max
    movzx edi, word ptr [rax]
    call  write_num
    say   xp_label
    elem  party.xp
    mov   edi, [rax]
    call  write_num
    say   nl
    say   rule
    elem  party.scores
    mov   r14, rax                  # the six scores, side by side
    xor   r15d, r15d
.Lshow_sheet_row:
    lea   rdi, [names4 + r15*4]
    mov   esi, 4
    call  write_buf
    movzx ebx, byte ptr [r14 + r15]
    cmp   ebx, 10
    jae   .Lshow_sheet_two_digits
    say   space
.Lshow_sheet_two_digits:
    mov   edi, ebx
    call  write_num
    say   mid
    mov   edi, ebx
    call  modifier
    add   eax, 1                    # -1,0,+1 -> 0,1,2
    lea   rdi, [mod_text + rax*2]
    mov   esi, 2
    call  write_buf
    say   close
    inc   r15d
    cmp   r15d, offset ABILITY_COUNT
    jb    .Lshow_sheet_row
    pop   rbx
    pop   r15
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

# edit_score(rdi = party*, esi = index): choose an ability, then give it a new score (written into the scores column)
edit_score:
    push  r12
    push  r13
    push  r14
    push  r15
    sub   rsp, 8
    mov   r12, rdi
    mov   r13d, esi
    mov   rdi, offset p_ability
    mov   esi, offset p_ability_len
    mov   edx, 1
    mov   ecx, offset ABILITY_COUNT
    call  ask_number
    cmp   rax, -1
    je    .Ledit_score_cancel
    mov   r14d, eax                 # ability number 1..6
    mov   rdi, offset p_score
    mov   esi, offset p_score_len
    mov   edx, 3
    mov   ecx, 18
    call  ask_number
    cmp   rax, -1
    je    .Ledit_score_cancel
    mov   r15d, eax
    elem  party.scores
    mov   [rax + r14 - 1], r15b     # r14 is 1..6 because ask_number guarantees the range
    say   updated
    jmp   .Ledit_score_out
.Ledit_score_cancel:
    say   cancelled
.Ledit_score_out:
    add   rsp, 8
    pop   r15
    pop   r14
    pop   r13
    pop   r12
    ret

# read_name(rdi = buffer of 32 bytes) -> eax = the length of the new name, or 0 if input ended first
# Asks until it gets a name of 1 to 32 printable ASCII characters, leaving it in the buffer. Nothing in the party is touched.
read_name:
    push  rbp
    mov   rbp, rsp
    push  rbx
    push  r12
    sub   rsp, 48                   # a 32-byte line buffer at [rsp]; keeps rsp aligned
    mov   r12, rdi
.Lread_name_ask:
    say   p_name
    lea   rdi, [rsp]
    mov   esi, offset NAME_MAX
    call  read_line
    cmp   rax, -1
    je    .Lread_name_cancel
    test  edx, edx
    jnz   .Lread_name_too_long
    test  rax, rax
    jz    .Lread_name_empty
    mov   rbx, rax                  # length
    xor   ecx, ecx
.Lread_name_check:
    movzx edx, byte ptr [rsp + rcx]
    sub   edx, 32                   # printable ASCII is 32..126, so edx must be 0..94
    cmp   edx, 94
    ja    .Lread_name_bad_char
    inc   ecx
    cmp   rcx, rbx
    jb    .Lread_name_check
    xor   ecx, ecx
.Lread_name_copy:
    mov   al, [rsp + rcx]
    mov   [r12 + rcx], al
    inc   ecx
    cmp   rcx, rbx
    jb    .Lread_name_copy
    say   updated
    mov   eax, ebx
    jmp   .Lread_name_out
.Lread_name_empty:
    say   err_empty
    jmp   .Lread_name_ask
.Lread_name_too_long:
    say   err_long
    jmp   .Lread_name_ask
.Lread_name_bad_char:
    say   err_char
    jmp   .Lread_name_ask
.Lread_name_cancel:
    say   cancelled
    xor   eax, eax
.Lread_name_out:
    add   rsp, 48
    pop   r12
    pop   rbx
    pop   rbp
    ret

# store_name(rdi = party*, esi = index, rdx = text, ecx = length): write a name into the name column's element
store_name:
    push  rbx
    push  r12
    mov   rbx, rdx
    mov   r12d, ecx
    mov   edx, esi
    mov   esi, offset party.name
    call  elem_ptr                  # rax = the element: length byte, then the characters
    mov   [rax], r12b
    lea   rdi, [rax + 1]
    mov   rsi, rbx
    mov   ecx, r12d
    cld
    rep movsb
    pop   r12
    pop   rbx
    ret

# edit_name(rdi = party*, esi = index) -> eax = 1 if the name was changed, 0 if input ended first
edit_name:
    push  rbx
    push  r12
    push  r13
    sub   rsp, 48
    mov   rbx, rdi
    mov   r12d, esi
    lea   rdi, [rsp]
    call  read_name
    test  eax, eax
    jz    .Ledit_name_out           # (eax is 0)
    mov   ecx, eax
    mov   rdi, rbx
    mov   esi, r12d
    lea   rdx, [rsp]
    call  store_name                # only now is the party changed
    mov   eax, 1
.Ledit_name_out:
    add   rsp, 48
    pop   r13
    pop   r12
    pop   rbx
    ret

# roll_scores(rdi = party*, esi = index): 3d6 for each ability, in order, then show the sheet
roll_scores:
    push  r12
    push  r13
    push  r14
    push  r15
    sub   rsp, 8
    mov   r12, rdi
    mov   r13d, esi
    say   rolled
    xor   r14d, r14d
.Lroll_scores_next:
    mov   edi, 3
    mov   esi, 6
    call  roll_dice                 # 3..18
    mov   r15d, eax
    elem  party.scores              # (asked again each time: nothing here can move the storage, but nothing relies on that)
    mov   [rax + r14], r15b
    inc   r14d
    cmp   r14d, offset ABILITY_COUNT
    jb    .Lroll_scores_next
    mov   rdi, r12
    mov   esi, r13d
    call  show_sheet
    add   rsp, 8
    pop   r15
    pop   r14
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
# "Validate, then commit" (Chapter 10): the name is read into a buffer on the STACK; the party is touched only after it was
# accepted. The new character starts as a copy of the default_party's character 0, column by column, and then gets its name.
add_character:
    push  rbp
    mov   rbp, rsp
    push  rbx
    push  r12
    sub   rsp, 48                   # the name buffer, 32 bytes, at [rsp]
    lea   rdi, [rsp]
    call  read_name
    test  eax, eax
    jz    .Ladd_character_out       # input ended: read_name already said so
    mov   ebx, eax                  # the name's length
    mov   r12d, [rip + party + vec.cap] # remember the capacity, to notice if the push grows it
    call  index_reserve             # room in the index first, so that nothing can fail after the party has changed
    test  eax, eax
    jz    .Ladd_character_oom
    mov   rdi, offset party
    lea   rsi, [rip + default_party]
    xor   edx, edx
    call  cols_append_from          # commit: one new element in every column
    test  eax, eax
    jz    .Ladd_character_oom
    mov   rdi, offset party
    mov   esi, [rip + party + vec.len]
    dec   esi                       # the new character's index
    lea   rdx, [rsp]
    mov   ecx, ebx
    call  store_name
    mov   esi, [rip + party + vec.len]
    dec   esi                       # the new character's row
    call  index_add_row             # ... and its entry in the index (it hashes the name just stored)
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
    add   rsp, 48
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

# has_current() -> eax = 1 if the party has a current character (i.e. is not empty)
has_current:
    xor   eax, eax
    cmp   dword ptr [rip + party + vec.len], 0
    setne al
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
    mov   rdi, offset party
    mov   esi, offset party.name
    mov   edx, [rip + current]
    call  elem_ptr
    mov   rdi, rax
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

# remove_character(): ask for a name; move that character from the party to the graveyard (the undo stack)
remove_character:
    push  rbp
    mov   rbp, rsp
    push  rbx
    push  r12
    push  r13
    sub   rsp, 56                   # [rsp] = 32-byte name buffer; [rsp + 32] = the index, for the graveyard's index vec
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
    mov   [rsp + 32], r12d
    lea   rdi, [rip + grave]
    lea   rsi, [rip + party]
    mov   edx, r12d
    call  cols_append_from          # copy the character, column by column, onto the graveyard ...
    test  eax, eax
    jz    .Lremove_character_oom
    lea   rdi, [rip + grave_from]
    lea   rsi, [rsp + 32]
    call  vec_push                  # ... and where it came from onto the index vec
    test  rax, rax
    jnz   .Lremove_character_pushed
    lea   rdi, [rip + grave]
    call  cols_pop                  # that failed: take the character off the graveyard again
    jmp   .Lremove_character_oom
.Lremove_character_pushed:
    say   removed_a
    mov   rdi, offset party
    mov   esi, offset party.name
    mov   edx, r12d
    call  elem_ptr
    mov   rdi, rax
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
    add   rsp, 56
    pop   r13
    pop   r12
    pop   rbx
    pop   rbp
    ret

# undo_remove(): move the most recently removed character from the graveyard back to where it was; it becomes the current one
undo_remove:
    push  rbx
    push  r12
    push  r13
    mov   r12d, [rip + grave + vec.len]
    test  r12d, r12d
    jz    .Lundo_remove_nothing
    dec   r12d                      # r12d = the graveyard's last entry
    lea   rdi, [rip + grave_from]
    mov   esi, r12d
    call  vec_get
    mov   ebx, [rax]                # the index it was removed from
    cmp   ebx, [rip + party + vec.len]
    jbe   .Lundo_remove_place
    mov   ebx, [rip + party + vec.len] # the party shrank since: put it at the end instead
.Lundo_remove_place:
    call  index_reserve             # room in the index first
    test  eax, eax
    jz    .Lundo_remove_oom
    lea   rdi, [rip + party]
    mov   esi, ebx
    lea   rdx, [rip + grave]
    mov   ecx, r12d
    call  cols_insert_from          # column by column, back into the party
    test  eax, eax
    jz    .Lundo_remove_oom
    mov   esi, ebx
    call  index_open_row            # the index: later rows moved up one place, and the restored character is entered
    lea   rdi, [rip + grave]
    call  cols_pop                  # only now is the entry taken off the graveyard
    lea   rdi, [rip + grave_from]
    xor   esi, esi
    call  vec_pop
    mov   [rip + current], ebx
    say   restored_a
    mov   rdi, offset party
    mov   esi, offset party.name
    mov   edx, ebx
    call  elem_ptr
    mov   rdi, rax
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
    pop   r13
    pop   r12
    pop   rbx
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
    lea   rdi, [rip + grave]
    call  party_init
    lea   rdi, [rip + grave_from]
    mov   esi, 4
    call  vec_init
    xor   ebx, ebx
.L_start_seed_party:                # copy the starting characters from seed_party into the party, column by column
    mov   rdi, offset party
    lea   rsi, [rip + seed_party]
    mov   edx, ebx
    call  cols_append_from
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
    call  has_current
    test  eax, eax
    jz    .L_start_party_empty
    mov   rdi, offset party
    mov   esi, [rip + current]
    call  show_sheet
    jmp   .L_start_main_loop
.L_start_edit_score:
    call  has_current
    test  eax, eax
    jz    .L_start_party_empty
    mov   rdi, offset party
    mov   esi, [rip + current]
    call  edit_score
.ifdef CORRUPT
    mov   rdi, offset party         # TEST ONLY: plant a bug. Level 0 is not allowed; the invariant check must notice
    mov   esi, offset party.level
    mov   edx, [rip + current]
    call  elem_ptr
    mov   byte ptr [rax], 0
.endif
.ifdef COLUMNBUG
    lea   rdi, [rip + party + party.hp_cur]   # TEST ONLY: plant a bug. The hp_cur column loses an element, so the columns disagree
    xor   esi, esi
    call  vec_pop
.endif
    jmp   .L_start_main_loop
.L_start_edit_name:
    call  has_current
    test  eax, eax
    jz    .L_start_party_empty
    mov   esi, [rip + current]
    call  index_hash_row            # the hash of the OLD name, read from the name column
    mov   r13d, eax
    mov   rdi, offset party
    mov   esi, [rip + current]
    call  edit_name
    test  eax, eax
    jz    .L_start_main_loop        # input ended: nothing changed
    mov   rdi, offset index         # the name changed: its entry in the index must change too
    mov   esi, r13d
    mov   edx, [rip + current]
    call  hmap_remove
    mov   esi, [rip + current]
    call  index_add_row             # (the entry just removed made room, so this cannot run out of memory)
    jmp   .L_start_main_loop
.L_start_roll:
    call  has_current
    test  eax, eax
    jz    .L_start_party_empty
    mov   rdi, offset party
    mov   esi, [rip + current]
    call  roll_scores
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
    lea   rdi, [rip + grave]
    call  party_free
    lea   rdi, [rip + grave_from]
    call  vec_free
    say   bye
    mov   eax, 60
    xor   edi, edi
    syscall
