# Exercise 3: find a character whose name STARTS WITH the text typed ("Pip" finds "Pip Underbough").
# The only change from name_equal: the lengths no longer have to be equal; the text must not be LONGER than the name.
.intel_syntax noprefix

.globl _start
.include "io.inc"
.include "character.inc"

.data
defstr found_text, "found: "
defstr none_text, "no match\n"
defstr nl, "\n"
.macro newchar name, level
1:  .fill character.name_len - (. - 1b), 1, 0
    .byte 3f - 2f                              # name_len
2:  .ascii "\name"                             # name ...
3:  .fill character.level - character.name - (3b - 2b), 1, 0   # ... padded with zeros to NAME_MAX
    .byte \level
    .fill character_size - (. - 1b), 1, 0      # padding at the end of the record
.endm
party:
    newchar "Brannoc Thistledown", 1
    newchar "Isolde Verrane", 2
    newchar "Pip Underbough", 1
.equ PARTY_COUNT, 3
q1:     .ascii "Pip"
q2:     .ascii "Isolde V"
q3:     .ascii "Zed"
q4:     .ascii "Pip Underbough and friends" # longer than the name: must NOT match

.text
# name_has_prefix(rdi = character*, rsi = text, edx = length) -> eax = 1 or 0 (case-sensitive here, to keep it short)
name_has_prefix:
    movzx eax, byte ptr [rdi + character.name_len]
    cmp   edx, eax
    ja    .Lname_has_prefix_no      # the text is longer than the whole name
    xor   ecx, ecx
.Lname_has_prefix_next:
    cmp   ecx, edx
    jae   .Lname_has_prefix_yes
    mov   al, [rdi + character.name + rcx]
    cmp   al, [rsi + rcx]
    jne   .Lname_has_prefix_no
    inc   ecx
    jmp   .Lname_has_prefix_next
.Lname_has_prefix_yes:
    mov   eax, 1
    ret
.Lname_has_prefix_no:
    xor   eax, eax
    ret

# try(rsi = text, edx = length): print the first character whose name starts with it
try:
    push  rbx
    push  r12
    push  r13
    mov   r12, rsi
    mov   r13d, edx
    mov   rbx, offset party
    xor   ecx, ecx
.Ltry_loop:
    cmp   ecx, offset PARTY_COUNT
    jae   .Ltry_none
    push  rcx
    mov   rdi, rbx
    mov   rsi, r12
    mov   edx, r13d
    call  name_has_prefix
    pop   rcx
    test  eax, eax
    jnz   .Ltry_hit
    add   rbx, offset character_size
    inc   ecx
    jmp   .Ltry_loop
.Ltry_hit:
    say   found_text
    lea   rdi, [rbx + character.name_len]
    call  write_p
    say   nl
    jmp   .Ltry_out
.Ltry_none:
    say   none_text
.Ltry_out:
    pop   r13
    pop   r12
    pop   rbx
    ret

_start:
    mov   rsi, offset q1
    mov   edx, 3
    call  try
    mov   rsi, offset q2
    mov   edx, 8
    call  try
    mov   rsi, offset q3
    mov   edx, 3
    call  try
    mov   rsi, offset q4
    mov   edx, 26
    call  try
    mov   eax, 60
    xor   edi, edi
    syscall
