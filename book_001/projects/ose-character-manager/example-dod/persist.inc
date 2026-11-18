# persist.inc - OSE character manager, Chapter 21: SAVE the party to a file and LOAD it back.
# Included by character.asm (after the party, the class names, and the helpers exist).
#
# THE SAVE FILE FORMAT (version 1). It is plain text so a person can read, edit, and compare it:
#
#     # OSE character manager save file          <- comment lines start with #; blank lines are ignored
#     format=1                                   <- the first line with content; the format version
#     current=0                                  <- the number (counting from 0) of the current character
#
#     [character]                                <- each character is one section ...
#     name=Brannoc Thistledown                   <- ... of key=value lines: the text after the FIRST = is the value
#     class=Fighter
#     level=1
#     xp=0
#     hp=8
#     hp_max=8
#     str=10
#     int=12
#     wis=14
#     dex=9
#     con=15
#     cha=11
#
# Rules: lines end with a newline (byte 10); keys are lower case; every key appears exactly once per character
# (in any order when LOADING; this program always WRITES them in the order above); unknown keys are errors.
# Ranges: name 1-32 printable ASCII characters; class Fighter, Cleric, Magic-User, or Thief; level 1-14; xp 0-4294967295;
# hp 0-65535 and not above hp_max; hp_max 1-65535; the six scores 3-18. `current` must name a character in the file.
#
# LOADING builds the new party on the side and replaces the real one only if the WHOLE file was accepted: a bad file
# changes nothing (Chapter 10: do not change program state until all of the input is valid).

.equ KEY_ROWS, 12
.equ KEY_STRIDE, 32                 # one row of key_table
.equ KEY_KIND, 8                    # 0 = a number, 1 = the name, 2 = the class
.equ KEY_OFF, 12                    # which column the value lives in (the column's vec offset inside a party)
.equ KEY_SIZE, 16                   # bytes: 1, 2, or 4
.equ KEY_MIN, 20
.equ KEY_MAX, 24
.equ KEY_ELEM, 28                   # where the value starts inside that column's element (0 except for the six scores)
.equ ALL_KEYS, 0xFFF                # one bit per row of key_table

.data
# The table that drives BOTH directions: a row per key, in the order the keys are written.
.macro keyrow key, kind, col, elem, size, min, max
    .quad \key
    .long \kind, \col, \size, \min, \max, \elem
.endm
key_table:
    keyrow k_name, 1, party.name, 0, 1, 0, 0
    keyrow k_class, 2, party.class, 0, 1, 0, 0
    keyrow k_level, 0, party.level, 0, 1, 1, 14
    keyrow k_xp, 0, party.xp, 0, 4, 0, 0xFFFFFFFF
    keyrow k_hp, 0, party.hp_cur, 0, 2, 0, 65535
    keyrow k_hp_max, 0, party.hp_max, 0, 2, 1, 65535
    keyrow k_str, 0, party.scores, 0, 1, 3, 18
    keyrow k_int, 0, party.scores, 1, 1, 3, 18
    keyrow k_wis, 0, party.scores, 2, 1, 3, 18
    keyrow k_dex, 0, party.scores, 3, 1, 3, 18
    keyrow k_con, 0, party.scores, 4, 1, 3, 18
    keyrow k_cha, 0, party.scores, 5, 1, 3, 18
k_name: .asciz "name"
k_class: .asciz "class"
k_level: .asciz "level"
k_xp: .asciz "xp"
k_hp: .asciz "hp"
k_hp_max: .asciz "hp_max"
k_str: .asciz "str"
k_int: .asciz "int"
k_wis: .asciz "wis"
k_dex: .asciz "dex"
k_con: .asciz "con"
k_cha: .asciz "cha"
s_format: .asciz "format"
s_current: .asciz "current"
s_character: .asciz "[character]"
t_header: .asciz "# OSE character manager save file\nformat=1\ncurrent="
t_section: .asciz "\n[character]\n"
t_equals: .asciz "="
t_newline: .asciz "\n"

p_save_z: .asciz "File name to save to: "
p_load_z: .asciz "File name to load from: "
defstr err_filename, "A file name must be 1 to 200 printable characters.\n"
defstr saved_a, "Saved "
defstr saved_b, " characters to "
defstr loaded_a, "Loaded "
defstr loaded_b, " characters from "
save_fail_a: .asciz "Could not save to "      # .asciz, not defstr: show_file_error prints it with write_z, which needs the 0 at the end
read_fail_a: .asciz "Could not read "
defstr colon_space, ": "
defstr load_fail_a, "Could not load that file. Nothing was changed. "
defstr line_word, "Line "
defstr empty_file, "Could not load that file. Nothing was changed. The file is empty or has only comments: there is no format=1 line.\n"

# one message per reason code 1..14 (parse_save returns the code)
reason_table:
    .quad why1, why2, why3, why4, why5, why6, why7, why8, why9, why10, why11, why12, why13, why14
why1: .asciz "the first line with content must be format=1.\n"
why2: .asciz "expected key=value.\n"
why3: .asciz "unknown key.\n"
why4: .asciz "this key was given twice.\n"
why5: .asciz "a whole number in the allowed range was expected.\n"
why6: .asciz "a name is 1 to 32 printable ASCII characters.\n"
why7: .asciz "unknown class (use Fighter, Cleric, Magic-User, or Thief).\n"
why8: .asciz "character data before the first [character] line.\n"
why9: .asciz "the character above is missing a key.\n"
why10: .asciz "hp is larger than hp_max.\n"
why11: .asciz "current is not a character in the file.\n"
why12: .asciz "out of memory.\n"
why13: .asciz "current must come before the first [character] line.\n"
why14: .asciz "unknown section (only [character] exists).\n"

.bss
out_vec:  .skip vec_size            # the text being built for a save: a vec of bytes
out_failed: .skip 4
ps_new:   .skip party_size          # the party being built while a file is parsed: seven columns, filled in place
ps_mask:  .skip 4                   # which keys the current [character] has had so far
ps_state: .skip 4                   # 0 = nothing yet, 1 = after format=1, 2 = inside a [character]
ps_current: .skip 4
ps_have_current: .skip 4

.text

# ======================================================================================================
# SAVING
# ======================================================================================================

# put_bytes(rdi = bytes, rsi = count): append to out_vec (sets out_failed if memory runs out)
put_bytes:
    push  rbx
    push  r12
    push  r13
    sub   rsp, 16                   # [rsp] = one byte
    mov   rbx, rdi
    mov   r12, rsi
    xor   r13d, r13d
.Lput_bytes_next:
    cmp   r13, r12
    jae   .Lput_bytes_done
    mov   al, [rbx + r13]
    mov   [rsp], al
    mov   rdi, offset out_vec
    mov   rsi, rsp
    call  vec_push
    test  rax, rax
    jnz   .Lput_bytes_ok
    mov   dword ptr [rip + out_failed], 1
.Lput_bytes_ok:
    inc   r13
    jmp   .Lput_bytes_next
.Lput_bytes_done:
    add   rsp, 16
    pop   r13
    pop   r12
    pop   rbx
    ret

# put_z(rdi = zero-terminated text): append to out_vec
put_z:
    push  rdi
    call  strlen
    pop   rdi
    mov   rsi, rax
    jmp   put_bytes

# put_num(edi = number): append its decimal digits to out_vec
put_num:
    push  rbp
    mov   rbp, rsp
    sub   rsp, 16
    lea   rsi, [rsp + 16]
    mov   eax, edi
    mov   ecx, 10
.Lput_num_digit:
    xor   edx, edx
    div   ecx
    add   dl, '0'
    dec   rsi
    mov   [rsi], dl
    test  eax, eax
    jnz   .Lput_num_digit
    lea   rdx, [rsp + 16]
    sub   rdx, rsi
    mov   rdi, rsi
    mov   rsi, rdx
    call  put_bytes
    leave
    ret

# serialize_party() -> eax = 1 if out_vec now holds the whole file, 0 if memory ran out
serialize_party:
    push  rbp
    mov   rbp, rsp
    push  rbx
    push  r12
    push  r13
    push  r14
    push  r15
    sub   rsp, 8
    mov   rdi, offset out_vec
    mov   esi, 1
    call  vec_init
    mov   dword ptr [rip + out_failed], 0
    lea   rdi, [rip + t_header]
    call  put_z
    mov   edi, [rip + current]
    call  put_num
    lea   rdi, [rip + t_newline]
    call  put_z
    xor   ebx, ebx                  # ebx = index of the character being written
.Lserialize_party_character:
    cmp   ebx, [rip + party + vec.len]
    jae   .Lserialize_party_done
    lea   rdi, [rip + t_section]
    call  put_z
    xor   r13d, r13d                # r13 = row of key_table
.Lserialize_party_row:
    cmp   r13d, KEY_ROWS
    jae   .Lserialize_party_next
    imul  eax, r13d, KEY_STRIDE
    lea   r14, [rip + key_table]
    add   r14, rax                  # r14 = this row
    mov   rdi, [r14]                # key
    call  put_z
    lea   rdi, [rip + t_equals]
    call  put_z
    mov   rdi, offset party         # the value is read straight out of its column
    mov   esi, [r14 + KEY_OFF]
    mov   edx, ebx
    call  elem_ptr
    mov   ecx, [r14 + KEY_ELEM]
    lea   r12, [rax + rcx]          # r12 = where the value is
    mov   eax, [r14 + KEY_KIND]
    cmp   eax, 1
    je    .Lserialize_party_name
    cmp   eax, 2
    je    .Lserialize_party_class
    mov   eax, [r14 + KEY_SIZE]     # a number of 1, 2, or 4 bytes
    cmp   eax, 1
    je    .Lserialize_party_byte
    cmp   eax, 2
    je    .Lserialize_party_word
    mov   edi, [r12]
    jmp   .Lserialize_party_number
.Lserialize_party_byte:
    movzx edi, byte ptr [r12]
    jmp   .Lserialize_party_number
.Lserialize_party_word:
    movzx edi, word ptr [r12]
.Lserialize_party_number:
    call  put_num
    jmp   .Lserialize_party_eol
.Lserialize_party_name:
    lea   rdi, [r12 + 1]            # the name column's element: the length byte, then the characters
    movzx esi, byte ptr [r12]
    call  put_bytes
    jmp   .Lserialize_party_eol
.Lserialize_party_class:
    movzx eax, byte ptr [r12]
    lea   rcx, [rip + class_names]
    mov   rdi, [rcx + rax*8]
    call  put_z
.Lserialize_party_eol:
    lea   rdi, [rip + t_newline]
    call  put_z
    inc   r13d
    jmp   .Lserialize_party_row
.Lserialize_party_next:
    inc   ebx
    jmp   .Lserialize_party_character
.Lserialize_party_done:
    mov   eax, 1
    sub   eax, [rip + out_failed]
    add   rsp, 8
    pop   r15
    pop   r14
    pop   r13
    pop   r12
    pop   rbx
    pop   rbp
    ret

# ask_filename(rdi = buffer of 208 bytes, rsi = prompt (zero-terminated)) -> eax = 1 if the buffer now holds a
# file name, 0 if the user cancelled or typed something unusable (a message has been shown)
ask_filename:
    push  rbx
    push  r12
    sub   rsp, 8
    mov   rbx, rdi
    mov   rdi, rsi
    call  write_z
    mov   rdi, rbx
    mov   esi, 200
    call  read_line
    cmp   rax, -1
    je    .Lask_filename_cancel
    test  edx, edx
    jnz   .Lask_filename_bad
    test  rax, rax
    jz    .Lask_filename_bad
    mov   r12, rax
    xor   ecx, ecx
.Lask_filename_check:
    movzx edx, byte ptr [rbx + rcx]
    sub   edx, 32
    cmp   edx, 94                   # printable ASCII only: 32..126
    ja    .Lask_filename_bad
    inc   ecx
    cmp   rcx, r12
    jb    .Lask_filename_check
    mov   byte ptr [rbx + r12], 0   # the zero byte that ends the name for the system call
    mov   eax, 1
    jmp   .Lask_filename_out
.Lask_filename_cancel:
    say   cancelled
    xor   eax, eax
    jmp   .Lask_filename_out
.Lask_filename_bad:
    say   err_filename
    xor   eax, eax
.Lask_filename_out:
    add   rsp, 8
    pop   r12
    pop   rbx
    ret

# show_file_error(rdi = what failed (a zero-terminated text), rsi = the file name, rdx = -errno)
show_file_error:
    push  rbx
    push  r12
    push  r13
    mov   r12, rsi
    mov   r13, rdx
    call  write_z
    mov   rdi, r12
    call  write_z
    say   colon_space
    mov   rdi, r13
    neg   rdi
    call  errno_name
    mov   rdi, rax
    call  write_z
    say   period
    pop   r13
    pop   r12
    pop   rbx
    ret

# save_party(): menu action. Ask for a file name, write the party as text, replace the file atomically.
save_party:
    push  rbp
    mov   rbp, rsp
    push  rbx
    sub   rsp, 216                  # [rsp] = the file name, 208 bytes
    mov   rdi, rsp
    lea   rsi, [rip + p_save_z]
    call  ask_filename
    test  eax, eax
    jz    .Lsave_party_out
    call  serialize_party
    test  eax, eax
    jz    .Lsave_party_nomem
    mov   rdi, rsp
    mov   rsi, [rip + out_vec + vec.data]
    mov   edx, [rip + out_vec + vec.len]
    call  file_save
    mov   rbx, rax                  # 0 or -errno
    mov   rdi, offset out_vec
    call  vec_free
    test  rbx, rbx
    js    .Lsave_party_failed
    say   saved_a
    mov   edi, [rip + party + vec.len]
    call  write_num
    say   saved_b
    mov   rdi, rsp
    call  write_z
    say   period
    jmp   .Lsave_party_out
.Lsave_party_failed:
    lea   rdi, [rip + save_fail_a]
    mov   rsi, rsp
    mov   rdx, rbx
    call  show_file_error
    jmp   .Lsave_party_out
.Lsave_party_nomem:
    mov   rdi, offset out_vec
    call  vec_free
    say   no_memory
.Lsave_party_out:
    add   rsp, 216
    pop   rbx
    pop   rbp
    ret

# ======================================================================================================
# LOADING
# ======================================================================================================

# key_equal(rdi = text, rsi = length, rdx = zero-terminated word) -> eax = 1 if the text is exactly the word
key_equal:
    xor   ecx, ecx
.Lkey_equal_next:
    movzx eax, byte ptr [rdx + rcx]
    test  al, al
    jz    .Lkey_equal_word_ended
    cmp   rcx, rsi
    jae   .Lkey_equal_no
    cmp   al, [rdi + rcx]
    jne   .Lkey_equal_no
    inc   rcx
    jmp   .Lkey_equal_next
.Lkey_equal_word_ended:
    xor   eax, eax
    cmp   rcx, rsi                  # equal only if the text ended at the same place
    sete  al
    ret
.Lkey_equal_no:
    xor   eax, eax
    ret

# store_field(edi = row of key_table, rsi = value text, rdx = its length) -> eax = 0, or a reason code
# Checks the value and stores it into its column, in the LAST element of ps_new: the character being read.
store_field:
    push  rbx
    push  r12
    push  r13
    push  r14
    sub   rsp, 8
    mov   r12, rsi                  # r12 = value text
    mov   r13, rdx                  # r13 = its length
    imul  eax, edi, KEY_STRIDE
    lea   rbx, [rip + key_table]
    add   rbx, rax                  # rbx = the row
    lea   rdi, [rip + ps_new]       # the element to write: this column, the last character, this offset inside the element
    mov   esi, [rbx + KEY_OFF]
    mov   edx, [rip + ps_new + vec.len]
    dec   edx
    call  elem_ptr
    mov   ecx, [rbx + KEY_ELEM]
    lea   r14, [rax + rcx]          # r14 = the destination
    mov   eax, [rbx + KEY_KIND]
    cmp   eax, 1
    je    .Lstore_field_name
    cmp   eax, 2
    je    .Lstore_field_class
    mov   rdi, r12                  # a number
    mov   rsi, r13
    call  parse_uint
    test  edx, edx
    jnz   .Lstore_field_bad_number
    cmp   eax, [rbx + KEY_MIN]
    jb    .Lstore_field_bad_number
    cmp   eax, [rbx + KEY_MAX]
    ja    .Lstore_field_bad_number
    mov   rdx, r14
    mov   ecx, [rbx + KEY_SIZE]
    cmp   ecx, 1
    je    .Lstore_field_byte
    cmp   ecx, 2
    je    .Lstore_field_word
    mov   [rdx], eax
    jmp   .Lstore_field_ok
.Lstore_field_byte:
    mov   [rdx], al
    jmp   .Lstore_field_ok
.Lstore_field_word:
    mov   [rdx], ax
    jmp   .Lstore_field_ok
.Lstore_field_name:
    test  r13, r13
    jz    .Lstore_field_bad_name
    cmp   r13, NAME_MAX
    ja    .Lstore_field_bad_name
    xor   ecx, ecx
.Lstore_field_name_check:
    movzx edx, byte ptr [r12 + rcx]
    sub   edx, 32
    cmp   edx, 94                   # printable ASCII only
    ja    .Lstore_field_bad_name
    inc   ecx
    cmp   rcx, r13
    jb    .Lstore_field_name_check
    mov   [r14], r13b               # the length byte
    lea   rdx, [r14 + 1]            # then the characters
    xor   ecx, ecx
.Lstore_field_name_copy:
    mov   al, [r12 + rcx]
    mov   [rdx + rcx], al
    inc   ecx
    cmp   rcx, r13
    jb    .Lstore_field_name_copy
    jmp   .Lstore_field_ok
.Lstore_field_class:
    xor   ebx, ebx                  # try each class name
.Lstore_field_class_next:
    mov   rdi, r12
    mov   rsi, r13
    lea   rcx, [rip + class_names]
    mov   rdx, [rcx + rbx*8]
    call  key_equal
    test  eax, eax
    jnz   .Lstore_field_class_found
    inc   ebx
    cmp   ebx, 4
    jb    .Lstore_field_class_next
    mov   eax, 7
    jmp   .Lstore_field_out
.Lstore_field_class_found:
    mov   [r14], bl
    jmp   .Lstore_field_ok
.Lstore_field_bad_name:
    mov   eax, 6
    jmp   .Lstore_field_out
.Lstore_field_bad_number:
    mov   eax, 5
    jmp   .Lstore_field_out
.Lstore_field_ok:
    xor   eax, eax
.Lstore_field_out:
    add   rsp, 8
    pop   r14
    pop   r13
    pop   r12
    pop   rbx
    ret

# finish_record() -> eax = 0, or a reason code: the [character] just read must be complete and sensible
# (it is already in the columns of ps_new: there is nothing to add, only to check)
finish_record:
    sub   rsp, 8
    cmp   dword ptr [rip + ps_mask], ALL_KEYS
    jne   .Lfinish_record_missing
    lea   rdi, [rip + ps_new]
    mov   esi, offset party.hp_cur
    mov   edx, [rip + ps_new + vec.len]
    dec   edx
    call  elem_ptr
    movzx ecx, word ptr [rax]       # hp_cur of the last character
    mov   r8d, ecx
    lea   rdi, [rip + ps_new]
    mov   esi, offset party.hp_max
    mov   edx, [rip + ps_new + vec.len]
    dec   edx
    call  elem_ptr
    cmp   r8w, [rax]
    ja    .Lfinish_record_hp
    xor   eax, eax
    jmp   .Lfinish_record_out
.Lfinish_record_missing:
    mov   eax, 9
    jmp   .Lfinish_record_out
.Lfinish_record_hp:
    mov   eax, 10
.Lfinish_record_out:
    add   rsp, 8
    ret

# parse_line(rdi = start of the line, rsi = end of the line) -> eax = 0, or a reason code
parse_line:
    push  rbx
    push  r12
    push  r13
    push  r14
    sub   rsp, 8
    mov   r12, rdi                  # r12 = start
    mov   r13, rsi                  # r13 = end
    cmp   r12, r13
    je    .Lparse_line_ok           # a blank line
    movzx eax, byte ptr [r12]
    cmp   al, '#'
    je    .Lparse_line_ok           # a comment
    cmp   al, '['
    je    .Lparse_line_section
    mov   rbx, r12                  # find the first '='
.Lparse_line_find_eq:
    cmp   rbx, r13
    jae   .Lparse_line_syntax
    cmp   byte ptr [rbx], '='
    je    .Lparse_line_have_eq
    inc   rbx
    jmp   .Lparse_line_find_eq
.Lparse_line_have_eq:
    cmp   rbx, r12
    je    .Lparse_line_syntax       # an empty key
    lea   r14, [rbx + 1]            # r14 = value text; its length is r13 - r14
    cmp   dword ptr [rip + ps_state], 0
    je    .Lparse_line_first_line

    mov   rdi, r12                  # "format" again?
    mov   rsi, rbx
    sub   rsi, r12
    lea   rdx, [rip + s_format]
    call  key_equal
    test  eax, eax
    jnz   .Lparse_line_twice
    mov   rdi, r12                  # "current"?
    mov   rsi, rbx
    sub   rsi, r12
    lea   rdx, [rip + s_current]
    call  key_equal
    test  eax, eax
    jnz   .Lparse_line_current
    cmp   dword ptr [rip + ps_state], 1
    je    .Lparse_line_outside      # a character key before any [character]
    xor   ecx, ecx                  # look the key up in key_table
.Lparse_line_lookup:
    mov   [rsp], ecx
    imul  eax, ecx, KEY_STRIDE
    lea   rdx, [rip + key_table]
    add   rdx, rax
    mov   rdx, [rdx]
    mov   rdi, r12
    mov   rsi, rbx
    sub   rsi, r12
    call  key_equal
    test  eax, eax
    jnz   .Lparse_line_found
    mov   ecx, [rsp]
    inc   ecx
    cmp   ecx, KEY_ROWS
    jb    .Lparse_line_lookup
    mov   eax, 3                    # unknown key
    jmp   .Lparse_line_out
.Lparse_line_found:
    mov   ecx, [rsp]
    mov   eax, 1
    shl   eax, cl
    test  [rip + ps_mask], eax
    jnz   .Lparse_line_twice
    or    [rip + ps_mask], eax
    mov   edi, ecx
    mov   rsi, r14
    mov   rdx, r13
    sub   rdx, r14
    call  store_field
    jmp   .Lparse_line_out

.Lparse_line_first_line:            # the first line with content must be format=1
    mov   rdi, r12
    mov   rsi, rbx
    sub   rsi, r12
    lea   rdx, [rip + s_format]
    call  key_equal
    test  eax, eax
    jz    .Lparse_line_not_format
    mov   rax, r13
    sub   rax, r14
    cmp   rax, 1
    jne   .Lparse_line_not_format
    cmp   byte ptr [r14], '1'
    jne   .Lparse_line_not_format
    mov   dword ptr [rip + ps_state], 1
    jmp   .Lparse_line_ok
.Lparse_line_not_format:
    mov   eax, 1
    jmp   .Lparse_line_out

.Lparse_line_current:
    cmp   dword ptr [rip + ps_state], 1
    jne   .Lparse_line_current_late
    cmp   dword ptr [rip + ps_have_current], 0
    jne   .Lparse_line_twice
    mov   rdi, r14
    mov   rsi, r13
    sub   rsi, r14
    call  parse_uint
    test  edx, edx
    jnz   .Lparse_line_number
    mov   [rip + ps_current], eax
    mov   dword ptr [rip + ps_have_current], 1
    jmp   .Lparse_line_ok

.Lparse_line_section:
    mov   rdi, r12
    mov   rsi, r13
    sub   rsi, r12
    lea   rdx, [rip + s_character]
    call  key_equal
    test  eax, eax
    jz    .Lparse_line_bad_section
    mov   eax, [rip + ps_state]
    test  eax, eax
    jz    .Lparse_line_not_format   # [character] before format=1
    cmp   eax, 2
    jne   .Lparse_line_start_record
    call  finish_record             # the section that is ending
    test  eax, eax
    jnz   .Lparse_line_out
.Lparse_line_start_record:
    lea   rdi, [rip + ps_new]       # a new character: one default element in every column, to be filled in by its keys
    lea   rsi, [rip + default_party]
    xor   edx, edx
    call  cols_append_from
    test  eax, eax
    jz    .Lparse_line_nomem
    mov   dword ptr [rip + ps_mask], 0
    mov   dword ptr [rip + ps_state], 2
    jmp   .Lparse_line_ok

.Lparse_line_nomem:
    mov   eax, 12
    jmp   .Lparse_line_out
.Lparse_line_syntax:
    mov   eax, 2
    jmp   .Lparse_line_out
.Lparse_line_twice:
    mov   eax, 4
    jmp   .Lparse_line_out
.Lparse_line_number:
    mov   eax, 5
    jmp   .Lparse_line_out
.Lparse_line_outside:
    mov   eax, 8
    jmp   .Lparse_line_out
.Lparse_line_current_late:
    mov   eax, 13
    jmp   .Lparse_line_out
.Lparse_line_bad_section:
    mov   eax, 14
    jmp   .Lparse_line_out
.Lparse_line_ok:
    xor   eax, eax
.Lparse_line_out:
    add   rsp, 8
    pop   r14
    pop   r13
    pop   r12
    pop   rbx
    ret

# parse_save(rdi = the file's text, rsi = its length) -> eax = 0 if the whole file is acceptable, else a reason code;
#                                                          edx = the line number where the problem was found
# On success ps_new holds the new party and ps_current the new current character; the caller then takes both.
# On failure ps_new holds a partly built party that the caller must party_free.
parse_save:
    push  rbp
    mov   rbp, rsp
    push  rbx
    push  r12
    push  r13
    push  r14
    push  r15
    sub   rsp, 8
    mov   r12, rdi                  # r12 = start of the current line
    lea   r13, [rdi + rsi]          # r13 = end of the text
    xor   r14d, r14d                # r14 = line number
    mov   dword ptr [rip + ps_state], 0
    mov   dword ptr [rip + ps_mask], 0
    mov   dword ptr [rip + ps_current], 0
    mov   dword ptr [rip + ps_have_current], 0
    lea   rdi, [rip + ps_new]
    call  party_init
.Lparse_save_line:
    cmp   r12, r13
    jae   .Lparse_save_end
    inc   r14d
    mov   rbx, r12                  # rbx = the end of this line: the newline, or the end of the text
.Lparse_save_find_end:
    cmp   rbx, r13
    jae   .Lparse_save_have_line
    cmp   byte ptr [rbx], 10
    je    .Lparse_save_have_line
    inc   rbx
    jmp   .Lparse_save_find_end
.Lparse_save_have_line:
    mov   rdi, r12
    mov   rsi, rbx
    call  parse_line
    test  eax, eax
    jnz   .Lparse_save_fail
    lea   r12, [rbx + 1]            # the next line starts after the newline
    jmp   .Lparse_save_line
.Lparse_save_end:
    mov   eax, [rip + ps_state]
    test  eax, eax
    jnz   .Lparse_save_has_format
    xor   r14d, r14d                # no line to blame: the file has no content at all
    mov   eax, 1                    # an empty file, or only comments
    jmp   .Lparse_save_fail
.Lparse_save_has_format:
    cmp   eax, 2
    jne   .Lparse_save_check_current
    call  finish_record             # the last section
    test  eax, eax
    jnz   .Lparse_save_fail
.Lparse_save_check_current:
    mov   eax, [rip + ps_current]
    cmp   eax, [rip + ps_new + vec.len]
    jb    .Lparse_save_success
    test  eax, eax                  # an empty party may say current=0
    jnz   .Lparse_save_bad_current
    cmp   dword ptr [rip + ps_new + vec.len], 0
    je    .Lparse_save_success
.Lparse_save_bad_current:
    mov   eax, 11
.Lparse_save_fail:
    mov   edx, r14d
    jmp   .Lparse_save_out
.Lparse_save_success:
    xor   eax, eax
    xor   edx, edx
.Lparse_save_out:
    add   rsp, 8
    pop   r15
    pop   r14
    pop   r13
    pop   r12
    pop   rbx
    pop   rbp
    ret

# load_party(): menu action. Ask for a file name, then load_path.
load_party:
    push  rbp
    mov   rbp, rsp
    sub   rsp, 208                  # [rsp] = the file name (200 bytes and a zero); 208 + rbp + return address keeps rsp aligned
    mov   rdi, rsp
    lea   rsi, [rip + p_load_z]
    call  ask_filename
    test  eax, eax
    jz    .Lload_party_out
    mov   rdi, rsp
    call  load_path
.Lload_party_out:
    leave
    ret

# load_path(rdi = file name, zero-terminated) -> eax = 1 if the party was replaced, 0 if not (the reason has been printed)
# Read and check the WHOLE file, and only then replace the party: a bad file changes nothing.
# Used by the menu (load_party) and by the command line (FILE argument).
load_path:
    push  rbp
    mov   rbp, rsp
    push  rbx
    push  r12
    push  r13
    push  r14
    mov   r14, rdi                  # r14 = the file name (it is printed in messages)
    call  file_load
    test  rax, rax
    jz    .Lload_path_unreadable
    mov   r12, rax                  # r12 = the text (heap memory: it must be freed)
    mov   rdi, rax
    mov   rsi, rdx
    call  parse_save
    mov   rbx, rax                  # rbx = reason (0 = fine)
    mov   r13, rdx                  # r13 = line number
.ifndef LEAK                        # (LEAK=1 is a TEST-ONLY build that forgets this free, so that check_leaks.py can be shown to work)
    mov   rdi, r12
    call  mem_free
.endif
    test  ebx, ebx
    jnz   .Lload_path_rejected

    mov   rdi, offset index_new     # accepted: the party is already built, in columns, in ps_new; build ITS index beside the old one (Chapter 17)
    lea   rsi, [rip + ps_new]
    call  index_build
    test  eax, eax
    jnz   .Lload_path_replace
    lea   rdi, [rip + ps_new]       # no memory for the index: give the new columns back; party and index are unchanged
    call  party_free
    jmp   .Lload_path_nomem
.Lload_path_replace:
    mov   rdi, offset party         # and only now replace the party
    call  party_free
    lea   rsi, [rip + ps_new]
    mov   rdi, offset party
    mov   ecx, party_size
    cld
    rep movsb                       # the new party's descriptors become the party
    call  index_swap_in             # ... and its index becomes the index
    lea   rdi, [rip + grave]        # old undo entries mention positions in the OLD party: forget them
    call  party_free
    lea   rdi, [rip + grave]
    call  party_init
    lea   rdi, [rip + grave_from]
    call  vec_free
    lea   rdi, [rip + grave_from]
    mov   esi, 4
    call  vec_init
    mov   eax, [rip + ps_current]
    mov   [rip + current], eax
    say   loaded_a
    mov   edi, [rip + party + vec.len]
    call  write_num
    say   loaded_b
    mov   rdi, r14
    call  write_z
    say   period
    mov   eax, 1
    jmp   .Lload_path_out
.Lload_path_nomem:                  # the file was fine but there is no memory for the index: the party is unchanged
    say   no_memory
    xor   eax, eax
    jmp   .Lload_path_out
.Lload_path_unreadable:
    lea   rdi, [rip + read_fail_a]
    mov   rsi, r14
    call  show_file_error
    xor   eax, eax
    jmp   .Lload_path_out
.Lload_path_rejected:
    lea   rdi, [rip + ps_new]
    call  party_free
    test  r13d, r13d
    jz    .Lload_path_empty_file
    say   load_fail_a
    say   line_word
    mov   edi, r13d
    call  write_num
    say   colon_space
    lea   rcx, [rip + reason_table]
    mov   rdi, [rcx + rbx*8 - 8]
    call  write_z
    xor   eax, eax
    jmp   .Lload_path_out
.Lload_path_empty_file:
    say   empty_file
    xor   eax, eax
.Lload_path_out:
    pop   r14
    pop   r13
    pop   r12
    pop   rbx
    pop   rbp
    ret
