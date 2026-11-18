# debugcheck.inc - OSE character manager, Chapter 22: INVARIANT CHECKS for a debug build.
# Assemble with   --defsym DEBUG=1   and the program calls check_party before every menu prompt.
# An invariant is something that must be true every time the program is idle (Chapter 6 used the word for loops). Here:
#   every character: name length 1-32 and printable ASCII; class 0-3; level 1-14; each score 3-18; hp_max at least 1 and hp not above it;
#   the party: `current` names a character (when there are any); (since Chapter 16) all seven columns have the same length;
#   and (since Chapter 17) the name index agrees with the party: one entry per character, each found at its own row.
# If one is false the program says WHICH, and for which character, on standard error and stops (exit status 70).
# With   --defsym DEBUG=2   it first executes int3, so a debugger stops at the very moment the damage is noticed.
# The checks cost time, so a normal build leaves them out. They find a bug the moment the data goes wrong, not whenever the
# wrong data happens to be used.

.data
iv_head: .asciz "INVARIANT VIOLATED: "
iv_name: .asciz "name length or characters"
iv_class: .asciz "class number"
iv_level: .asciz "level"
iv_score: .asciz "ability score"
iv_hp: .asciz "hit points"
iv_current: .asciz "current character number"
iv_columns: .asciz "the party's columns have different lengths"
iv_index: .asciz "the name index disagrees with the party"
iv_char: .asciz " (character "
iv_end: .asciz ")\n"


.text
# invariant_failed(rdi = what (zero-terminated), esi = character number counting from 1, or 0 for "not about one character")
invariant_failed:
    push  rbx
    push  r12
    sub   rsp, 8
    mov   rbx, rdi
    mov   r12d, esi
.if DEBUG >= 2
    int3                            # a debugger stops HERE; `bt` and `register read` show the state at the moment of detection
.endif
    lea   rdi, [rip + iv_head]
    call  write_err_z
    mov   rdi, rbx
    call  write_err_z
    test  r12d, r12d
    jz    .Linvariant_failed_end
    lea   rdi, [rip + iv_char]
    call  write_err_z
    mov   edi, r12d
    call  write_err_num             # the number, on standard error like the rest of the message
    lea   rdi, [rip + iv_end]
    call  write_err_z
    jmp   .Linvariant_failed_exit
.Linvariant_failed_end:
    lea   rdi, [rip + t_newline]
    call  write_err_z
.Linvariant_failed_exit:
    mov   eax, 60
    mov   edi, 70                   # EX_SOFTWARE: an internal error
    syscall

# check_party(): returns if every invariant holds; otherwise it does not return
# dc_elem(esi = column offset) -> rax = element of character ebx in that column of the party
dc_elem:
    lea   rdi, [rip + party]
    mov   edx, ebx
    jmp   elem_ptr

check_party:
    push  rbx
    push  r12
    push  r13
    push  r14
    push  r15
    sub   rsp, 8
    mov   ebx, 1                    # the columns must agree on how many characters there are
.Lcheck_party_columns:
    imul  eax, ebx, vec_size
    lea   rcx, [rip + party]
    mov   eax, [rcx + rax + vec.len]
    cmp   eax, [rip + party + vec.len]
    jne   .Lcheck_party_bad_columns
    inc   ebx
    cmp   ebx, offset PARTY_COLS
    jb    .Lcheck_party_columns
    xor   ebx, ebx                  # ebx = index of the character being checked
.Lcheck_party_next:
    cmp   ebx, [rip + party + vec.len]
    jae   .Lcheck_party_current
    lea   r13d, [rbx + 1]           # r13d = the character number for messages
    mov   r14, offset party         # (the columns are read in place: there is no record to gather)
    mov   esi, offset party.name
    call  dc_elem
    movzx edx, byte ptr [rax]       # the name column's element: the length byte ...
    test  edx, edx
    jz    .Lcheck_party_bad_name
    cmp   edx, NAME_MAX
    ja    .Lcheck_party_bad_name
    lea   r12, [rax + 1]            # ... then the characters
    mov   r15d, edx
    xor   ecx, ecx
.Lcheck_party_name_char:
    movzx edx, byte ptr [r12 + rcx]
    sub   edx, 32
    cmp   edx, 94
    ja    .Lcheck_party_bad_name
    inc   ecx
    cmp   ecx, r15d
    jb    .Lcheck_party_name_char
    mov   esi, offset party.class
    call  dc_elem
    cmp   byte ptr [rax], 3
    ja    .Lcheck_party_bad_class
    mov   esi, offset party.level
    call  dc_elem
    movzx eax, byte ptr [rax]
    sub   eax, 1
    cmp   eax, 13                   # level 1..14
    ja    .Lcheck_party_bad_level
    mov   esi, offset party.scores
    call  dc_elem
    mov   r12, rax
    xor   ecx, ecx
.Lcheck_party_score:
    movzx eax, byte ptr [r12 + rcx]
    sub   eax, 3
    cmp   eax, 15                   # score 3..18
    ja    .Lcheck_party_bad_score
    inc   ecx
    cmp   ecx, 6
    jb    .Lcheck_party_score
    mov   esi, offset party.hp_max
    call  dc_elem
    movzx r15d, word ptr [rax]
    test  r15d, r15d
    jz    .Lcheck_party_bad_hp
    mov   esi, offset party.hp_cur
    call  dc_elem
    cmp   r15w, [rax]
    jb    .Lcheck_party_bad_hp
    inc   ebx
    jmp   .Lcheck_party_next
.Lcheck_party_current:
    call  index_check               # Chapter 17: every name is in the index at its own row, and nothing else is
    test  eax, eax
    jz    .Lcheck_party_bad_index
    mov   eax, [rip + party + vec.len]
    test  eax, eax
    jz    .Lcheck_party_ok          # an empty party has no current character to check
    cmp   [rip + current], eax
    jae   .Lcheck_party_bad_current
.Lcheck_party_ok:
    add   rsp, 8
    pop   r15
    pop   r14
    pop   r13
    pop   r12
    pop   rbx
    ret
.Lcheck_party_bad_name:
    lea   rdi, [rip + iv_name]
    jmp   .Lcheck_party_fail
.Lcheck_party_bad_columns:
    lea   rdi, [rip + iv_columns]
    xor   r13d, r13d                # not about one character
    jmp   .Lcheck_party_fail
.Lcheck_party_bad_index:
    lea   rdi, [rip + iv_index]
    xor   r13d, r13d                # not about one character
    jmp   .Lcheck_party_fail
.Lcheck_party_bad_class:
    lea   rdi, [rip + iv_class]
    jmp   .Lcheck_party_fail
.Lcheck_party_bad_level:
    lea   rdi, [rip + iv_level]
    jmp   .Lcheck_party_fail
.Lcheck_party_bad_score:
    lea   rdi, [rip + iv_score]
    jmp   .Lcheck_party_fail
.Lcheck_party_bad_hp:
    lea   rdi, [rip + iv_hp]
    jmp   .Lcheck_party_fail
.Lcheck_party_bad_current:
    lea   rdi, [rip + iv_current]
    xor   r13d, r13d
.Lcheck_party_fail:
    mov   esi, r13d
    call  invariant_failed          # does not return
