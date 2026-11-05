; Exercise 3: find a character whose name STARTS WITH the text typed ("Pip" finds "Pip Underbough").
; The only change from name_equal: the lengths no longer have to be equal; the text must not be LONGER than the name.
default rel
global _start
%include "io.inc"
%include "character.inc"

section .data
defstr found_text, "found: "
defstr none_text,  "no match", 10
defstr nl, 10
%macro newchar 2
    %strlen %%len %1
    istruc character
        at character.name_len, db %%len
        at character.name,     db %1
        at character.level,    db %2
    iend
%endmacro
party:
    newchar "Brannoc Thistledown", 1
    newchar "Isolde Verrane", 2
    newchar "Pip Underbough", 1
PARTY_COUNT equ 3
q1: db "Pip"
q2: db "Isolde V"
q3: db "Zed"
q4: db "Pip Underbough and friends"        ; longer than the name: must NOT match

section .text
; name_has_prefix(rdi = character*, rsi = text, edx = length) -> eax = 1 or 0 (case-sensitive here, to keep it short)
name_has_prefix:
    movzx eax, byte [rdi + character.name_len]
    cmp   edx, eax
    ja    .no                       ; the text is longer than the whole name
    xor   ecx, ecx
.next:
    cmp   ecx, edx
    jae   .yes
    mov   al, [rdi + character.name + rcx]
    cmp   al, [rsi + rcx]
    jne   .no
    inc   ecx
    jmp   .next
.yes:
    mov   eax, 1
    ret
.no:
    xor   eax, eax
    ret

; try(rsi = text, edx = length): print the first character whose name starts with it
try:
    push  rbx
    push  r12
    push  r13
    mov   r12, rsi
    mov   r13d, edx
    mov   rbx, party
    xor   ecx, ecx
.loop:
    cmp   ecx, PARTY_COUNT
    jae   .none
    push  rcx
    mov   rdi, rbx
    mov   rsi, r12
    mov   edx, r13d
    call  name_has_prefix
    pop   rcx
    test  eax, eax
    jnz   .hit
    add   rbx, character_size
    inc   ecx
    jmp   .loop
.hit:
    say   found_text
    lea   rdi, [rbx + character.name_len]
    call  write_p
    say   nl
    jmp   .out
.none:
    say   none_text
.out:
    pop   r13
    pop   r12
    pop   rbx
    ret

_start:
    mov   rsi, q1
    mov   edx, 3
    call  try
    mov   rsi, q2
    mov   edx, 8
    call  try
    mov   rsi, q3
    mov   edx, 3
    call  try
    mov   rsi, q4
    mov   edx, 26
    call  try
    mov   eax, 60
    xor   edi, edi
    syscall
