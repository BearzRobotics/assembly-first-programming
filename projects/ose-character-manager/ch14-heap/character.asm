; character.asm - OSE character manager, Chapter 14: the party lives on the HEAP and can grow.
; The four starting characters are copied from a template in .data into memory from mem_alloc (lib/heap.inc);
; option 7 adds a character (the storage doubles when full) and option 8 lists the party.
; Options 1-5 still work on the first character. Because the storage can MOVE when it grows, no code keeps
; the address of a character across a call that might add one: every action re-reads `party_ptr`.
; Earlier header (Chapter 13) follows.
; character.asm - OSE character manager, Chapter 13: a PARTY of four characters, and a search by name.
; Option 6 looks a name up in the party with a linear search (name_equal, find_by_name, find_character).
; Options 1-5 still work on the first character, `hero`; Chapter 15 lets you choose.
; Earlier header (Chapter 12) follows.
; character.asm - OSE character manager, Chapter 12: the same program, built around a RECORD.
; (Based on Checkpoint C.) The character is one record (see lib/character.inc) and every function
; that works on a character receives a POINTER to it in rdi. Behavior: unchanged (see the tests).
; Earlier header follows.
; character.asm - OSE character manager, CHECKPOINT C:
;   Checkpoint B (menu, modifiers, validated input) plus dice: roll 3d6 ability scores, in order,
;   with a random generator seeded from the system (or from a number you choose, for repeatable runs).
; SIMPLIFIED RULE (this book's own, not the OSE table): 3-8 -> -1, 9-12 -> 0, 13-18 -> +1.
; Build: make    Run: ./character
; Try:   printf '2\n3\n17\n1\nq\n' | ./character
default rel
global _start
%include "io.inc"
%include "random.inc"
%include "character.inc"
%include "heap.inc"


section .data
defstr title,        "=== Character Sheet ===", 10
defstr name_label,   "Name:  "
defstr class_label,  "Class: "
defstr level_label,  "    Level: "
defstr hp_label,     "HP: "
defstr slash,        "/"
defstr xp_label,     "   XP: "
defstr rule,         "-----------------------", 10
defstr nl,           10
defstr space,        " "
defstr mid,          "  (mod "
defstr close,        ")", 10
defstr menu,         10, "1) Show character sheet", 10, "2) Edit an ability score", 10, "3) Edit the name", 10, "4) Roll new ability scores (3d6, in order)", 10, "5) Set the random seed (repeatable rolls)", 10, "6) Find a character by name", 10, "7) Add a character", 10, "8) List the party", 10, "q) Quit", 10, "> "
defstr unknown,      "Unknown choice.", 10
defstr bye,          "Goodbye.", 10
defstr updated,      "Updated.", 10
defstr cancelled,    "Input ended; nothing changed.", 10
defstr p_ability,    "Ability (1=STR 2=INT 3=WIS 4=DEX 5=CON 6=CHA): "
defstr p_score,      "New score (3-18): "
defstr p_seed,       "Seed (0-4294967295): "
defstr seed_set,     "Seed set to "
defstr period,       ".", 10
defstr rolled,       "Rolled 3d6 for each ability:", 10
defstr no_system_rng, "Could not read system randomness; using a fixed seed (rolls will repeat).", 10
defstr p_find,       "Name to find (not case sensitive): "
defstr no_such,      "No character has that name.", 10
defstr looked_at,    "Looked at "
defstr looked_of,    " of "
defstr looked_end,   " characters.", 10
defstr grown_a,      "(party storage grown to room for "
defstr grown_b,      " characters)", 10
defstr added_a,      "Added. The party now has "
defstr added_b,      " characters.", 10
defstr no_memory,    "Out of memory; the character was not added.", 10
defstr startup_fail, "Could not allocate memory for the party.", 10
defstr dot_space,    ". "
defstr lvl_open,     " (level "
defstr lvl_close,    ")", 10
defstr p_name,       "New name (1-32 characters): "
defstr err_number,   "Please type a whole number.", 10
defstr err_from,     "Please enter a number from "
defstr err_to,       " to "
defstr err_end,      ".", 10
defstr err_empty,    "A name cannot be empty.", 10
defstr err_long,     "That name is longer than 32 characters.", 10
defstr err_char,     "Names may use only letters, digits, spaces and punctuation (plain ASCII).", 10

; newchar NAME, class_id, level, hit points, six scores: one filled-in character record. %strlen computes the name's length.
%macro newchar 5+
    %strlen %%len %1
    istruc character
        at character.xp,       dd 0
        at character.hp_max,   dw %4
        at character.hp_cur,   dw %4
        at character.name_len, db %%len
        at character.name,     db %1
        at character.class_id, db %2
        at character.level,    db %3
        at character.scores,   db %5    ; STR INT WIS DEX CON CHA
    iend
%endmacro

; The starting party: four records one after another, an ARRAY OF RECORDS (stride character_size).
; This is only a TEMPLATE: at start-up it is copied into heap memory, and the heap copy is the real party.
PARTY_START equ 4
party_template:
    newchar "Brannoc Thistledown", 0, 1, 8, 10, 12, 14, 9, 15, 11      ; class 0 = Fighter
    newchar "Isolde Verrane",      1, 2, 9, 9, 13, 16, 11, 10, 12      ; Cleric
    newchar "Pip Underbough",      3, 1, 4, 8, 12, 9, 17, 10, 13       ; Thief
    newchar "Zenobar the Grey",    2, 3, 6, 7, 17, 13, 10, 8, 11       ; Magic-User

; The record a newly added character starts as (the name is replaced by the one the user types).
new_template:
    newchar "Unnamed", 0, 1, 4, 10, 10, 10, 10, 10, 10

; Class names: an array of 8-byte POINTERS to zero-terminated strings, indexed by class_id.
class_names: dq cls_fighter, cls_cleric, cls_magic_user, cls_thief
cls_fighter:    db "Fighter", 0
cls_cleric:     db "Cleric", 0
cls_magic_user: db "Magic-User", 0
cls_thief:      db "Thief", 0
names4: db "STR ", "INT ", "WIS ", "DEX ", "CON ", "CHA "
mod_text: db "-1", " 0", "+1"               ; modifier -1, 0, +1  ->  index 0, 1, 2

section .bss
choice: resb 16
party_ptr:   resq 1                 ; address of the first record (changes when the storage grows)
party_count: resd 1                 ; how many characters there are
party_cap:   resd 1                 ; how many the storage has room for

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

; show_sheet(rdi = character*): print the whole character sheet
show_sheet:
    push  r12
    push  r13
    push  r14                       ; three pushes: rsp is 16-aligned again (entry: 8 mod 16)
    mov   r14, rdi                  ; r14 = pointer to the character (callee-saved: survives the calls)
    say   title
    say   name_label
    lea   rdi, [r14 + character.name_len]   ; write_p wants the address of the LENGTH byte
    call  write_p
    say   nl
    say   class_label
    movzx eax, byte [r14 + character.class_id]
    mov   rdi, [class_names + rax*8]        ; the class's name: load the pointer from the table
    call  write_z
    say   level_label
    movzx edi, byte [r14 + character.level]
    call  write_num
    say   nl
    say   hp_label                  ; NEW: hit points and experience, straight from the record's fields
    movzx edi, word [r14 + character.hp_cur]        ; "word" = 2 bytes
    call  write_num
    say   slash
    movzx edi, word [r14 + character.hp_max]
    call  write_num
    say   xp_label
    mov   edi, [r14 + character.xp]                 ; 4 bytes
    call  write_num
    say   nl
    say   rule
    xor   r12d, r12d
.row:
    lea   rdi, [names4 + r12*4]
    mov   esi, 4
    call  write_buf
    movzx r13d, byte [r14 + character.scores + r12]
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
    pop   r14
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
    jz    .parsed
    cmp   edx, 3
    je    .range                    ; a whole number, but too big for 32 bits: show the allowed range
    jmp   .not_number
.parsed:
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

; edit_score(rdi = character*): choose an ability, then give it a new score
edit_score:
    push  r12
    push  r13
    sub   rsp, 8                    ; alignment (two pushes + 8)
    mov   r13, rdi                  ; r13 = the character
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
    mov   [r13 + character.scores + r12 - 1], al    ; r12 is 1..6 because ask_number guarantees the range
    say   updated
    jmp   .out
.cancel:
    say   cancelled
.out:
    add   rsp, 8
    pop   r13
    pop   r12
    ret

; edit_name(rdi = character*) -> eax = 1 if the name was changed, 0 if input ended first
; Reads a new name; only printable ASCII is accepted
edit_name:
    push  rbp
    mov   rbp, rsp
    push  rbx
    push  r12
    sub   rsp, 48                   ; a 32-byte line buffer at [rsp]; keeps rsp aligned
    mov   r12, rdi                  ; r12 = the character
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
    mov   [r12 + character.name_len], bl    ; only now is the real name changed
    xor   ecx, ecx
.copy:
    mov   al, [rsp + rcx]
    mov   [r12 + character.name + rcx], al
    inc   ecx
    cmp   rcx, rbx
    jb    .copy
    say   updated
    mov   eax, 1                    ; result: the name was changed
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
    xor   eax, eax                  ; result: nothing was changed
.out:
    add   rsp, 48
    pop   r12
    pop   rbx
    pop   rbp
    ret

; roll_scores(rdi = character*): 3d6 for each ability, in order, then show the sheet
roll_scores:
    push  r12
    push  r13
    sub   rsp, 8                    ; alignment
    mov   r13, rdi
    say   rolled
    xor   r12d, r12d
.next:
    mov   edi, 3
    mov   esi, 6
    call  roll_dice                 ; 3..18
    mov   [r13 + character.scores + r12], al
    inc   r12d
    cmp   r12d, ABILITY_COUNT
    jb    .next
    mov   rdi, r13
    call  show_sheet
    add   rsp, 8
    pop   r13
    pop   r12
    ret

; name_equal(rdi = character*, rsi = text, edx = length) -> eax = 1 if the character's name equals the text,
; ignoring upper/lower case (ASCII letters only), else 0.
; Different lengths cannot be equal, so that is checked first. Then compare byte by byte.
name_equal:
    movzx eax, byte [rdi + character.name_len]
    cmp   eax, edx
    jne   .no
    xor   ecx, ecx
.next:
    cmp   ecx, edx
    jae   .yes                      ; every byte matched
    movzx eax, byte [rdi + character.name + rcx]
    movzx r8d, byte [rsi + rcx]
    lea   r9d, [rax - 'A']          ; fold upper case to lower: ONLY for the letters A..Z.
    cmp   r9d, 25                   ; (Setting bit 5 of every byte would also change '@', '[', and others.)
    ja    .a_done
    add   eax, 32
.a_done:
    lea   r9d, [r8 - 'A']
    cmp   r9d, 25
    ja    .b_done
    add   r8d, 32
.b_done:
    cmp   eax, r8d
    jne   .no
    inc   ecx
    jmp   .next
.yes:
    mov   eax, 1
    ret
.no:
    xor   eax, eax
    ret

; find_by_name(rdi = first record, esi = count, rdx = text, ecx = length) -> rax = index or -1; rdx = records examined
; A LINEAR SEARCH over an array of records: step by character_size, stop at the first match.
find_by_name:
    push  rbx
    push  r12
    push  r13
    push  r14
    push  r15
    mov   r12, rdi                  ; the current record
    mov   r13d, esi                 ; count
    mov   r14, rdx                  ; the text
    mov   r15d, ecx                 ; its length
    xor   ebx, ebx                  ; index
.next:
    cmp   ebx, r13d
    jae   .missing
    mov   rdi, r12
    mov   rsi, r14
    mov   edx, r15d
    call  name_equal
    test  eax, eax
    jnz   .found
    add   r12, character_size       ; the next record: the stride is the record SIZE (Chapter 12)
    inc   ebx
    jmp   .next
.found:
    mov   eax, ebx
    lea   edx, [rbx + 1]
    jmp   .out
.missing:
    mov   rax, -1
    mov   edx, r13d
.out:
    pop   r15
    pop   r14
    pop   r13
    pop   r12
    pop   rbx
    ret

; find_character(): ask for a name, look it up in the party, show the sheet if found
find_character:
    push  rbp
    mov   rbp, rsp
    push  rbx
    push  r12
    sub   rsp, 48                   ; a 32-byte line buffer at [rsp]
    say   p_find
    lea   rdi, [rsp]
    mov   esi, NAME_MAX
    call  read_line
    cmp   rax, -1
    je    .cancel
    test  edx, edx
    jnz   .none                     ; longer than any name
    test  rax, rax
    jz    .none                     ; empty
    mov   rbx, rax
    mov   rdi, [party_ptr]
    mov   esi, [party_count]
    lea   rdx, [rsp]
    mov   ecx, ebx
    call  find_by_name
    mov   r12d, edx                 ; how many records were examined
    cmp   rax, -1
    je    .not_found
    imul  eax, eax, character_size  ; byte offset of the record = index * size
    mov   rdi, [party_ptr]
    add   rdi, rax
    call  show_sheet
    jmp   .report
.not_found:
    say   no_such
.report:
    say   looked_at
    mov   edi, r12d
    call  write_num
    say   looked_of
    mov   edi, [party_count]
    call  write_num
    say   looked_end
    jmp   .out
.none:
    say   no_such
    jmp   .out
.cancel:
    say   cancelled
.out:
    add   rsp, 48
    pop   r12
    pop   rbx
    pop   rbp
    ret

; add_character(): ask for a name, then add a new character to the party, growing the storage if it is full.
; "Validate, then commit" (Chapter 10): the new character is built in a temporary record on the STACK; the party
; is touched only after the name was accepted.
add_character:
    push  rbp
    mov   rbp, rsp
    push  rbx
    push  r12
    sub   rsp, 64                   ; the temporary record, 52 bytes, at [rsp]
    lea   rdi, [rsp]
    mov   rsi, new_template
    mov   ecx, character_size
    cld
    rep movsb
    lea   rdi, [rsp]
    call  edit_name
    test  eax, eax
    jz    .out                      ; input ended: edit_name already said so
    mov   eax, [party_count]
    cmp   eax, [party_cap]
    jb    .room
    mov   r12d, [party_cap]         ; full: make room for twice as many
    add   r12d, r12d
    mov   rdi, [party_ptr]
    mov   eax, r12d
    imul  rsi, rax, character_size
    call  mem_resize
    test  rax, rax
    jz    .oom                      ; the old storage is still valid
    mov   [party_ptr], rax          ; the storage may have MOVED
    mov   [party_cap], r12d
    say   grown_a
    mov   edi, r12d
    call  write_num
    say   grown_b
.room:
    mov   eax, [party_count]
    imul  eax, eax, character_size  ; offset of the first free slot
    mov   rdi, [party_ptr]
    add   rdi, rax
    lea   rsi, [rsp]
    mov   ecx, character_size
    cld
    rep movsb                       ; commit: copy the finished record into the party
    inc   dword [party_count]
    say   added_a
    mov   edi, [party_count]
    call  write_num
    say   added_b
    jmp   .out
.oom:
    say   no_memory
.out:
    add   rsp, 64
    pop   r12
    pop   rbx
    pop   rbp
    ret

; list_party(): one line per character
list_party:
    push  rbx
    push  r12
    push  r13
    mov   rbx, [party_ptr]
    xor   r12d, r12d
.row:
    cmp   r12d, [party_count]
    jae   .done
    lea   edi, [r12 + 1]
    call  write_num
    say   dot_space
    lea   rdi, [rbx + character.name_len]
    call  write_p
    say   lvl_open
    movzx edi, byte [rbx + character.level]
    call  write_num
    say   lvl_close
    add   rbx, character_size
    inc   r12d
    jmp   .row
.done:
    pop   r13
    pop   r12
    pop   rbx
    ret

; set_seed(): seed the generator from a number the user chooses
set_seed:
    push  r12
    mov   rdi, p_seed
    mov   esi, p_seed_len
    xor   edx, edx                  ; min 0
    mov   ecx, 0xFFFFFFFF           ; max 4294967295
    call  ask_number
    cmp   rax, -1
    je    .cancel
    mov   r12d, eax                 ; keep the seed across the calls below
    mov   edi, r12d
    call  rng_seed
    say   seed_set
    mov   edi, r12d
    call  write_num
    say   period
    pop   r12
    ret
.cancel:
    say   cancelled
    pop   r12
    ret

; ---- the main loop (Chapter 6), now with functions and validated input --------------------
_start:
    mov   edi, PARTY_START * character_size
    call  mem_alloc
    test  rax, rax
    jnz   .have_memory
    say   startup_fail
    mov   eax, 60
    mov   edi, 1
    syscall
.have_memory:
    mov   [party_ptr], rax
    mov   dword [party_count], PARTY_START
    mov   dword [party_cap], PARTY_START
    mov   rdi, rax
    mov   rsi, party_template
    mov   ecx, PARTY_START * character_size
    cld
    rep movsb                       ; copy the template into the heap block
    call  rng_seed_system           ; real randomness from the kernel
    test  rax, rax
    jz    .main_loop
    mov   edi, 1                    ; no system randomness: fall back to a fixed seed, and say so
    call  rng_seed
    say   no_system_rng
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
    je    .roll
    cmp   bl, '5'
    je    .seed
    cmp   bl, '6'
    je    .find
    cmp   bl, '7'
    je    .add
    cmp   bl, '8'
    je    .list
    cmp   bl, 'q'
    je    .quit
    cmp   bl, 'Q'
    je    .quit
.unknown:
    say   unknown
    jmp   .main_loop
.show:
    mov   rdi, [party_ptr]
    call  show_sheet
    jmp   .main_loop
.edit_score:
    mov   rdi, [party_ptr]
    call  edit_score
    jmp   .main_loop
.edit_name:
    mov   rdi, [party_ptr]
    call  edit_name
    jmp   .main_loop
.roll:
    mov   rdi, [party_ptr]
    call  roll_scores
    jmp   .main_loop
.seed:
    call  set_seed
    jmp   .main_loop
.find:
    call  find_character
    jmp   .main_loop
.add:
    call  add_character
    jmp   .main_loop
.list:
    call  list_party
    jmp   .main_loop
.quit:
    mov   rdi, [party_ptr]          ; give the storage back (the system would anyway at exit; tidy habits matter)
    call  mem_free
    say   bye
    mov   eax, 60
    xor   edi, edi
    syscall
