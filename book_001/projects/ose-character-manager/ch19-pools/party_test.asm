# party_test.asm - tests lib/party.inc on its own, with hit points up to 65535 and a party whose size is not a multiple of 8
# (so the eight-at-a-time loops AND their leftover loops both run). Prints lines that party_test.py compares with a model.
.intel_syntax noprefix

.globl _start
.include "io.inc"
.include "character.inc"
.include "vec.inc"
.include "party.inc"

.equ N, 19

.data
defstr l_xp, "total xp "
defstr l_hp, "hp "
defstr l_slash, "/"
defstr l_heal, "after heal "
defstr l_hurt, "after hurt x"
defstr l_colon, ": "
defstr l_round, "round-trip ok\n"
defstr l_bad, "round-trip FAILED\n"
defstr l_nl, "\n"

.bss
party: .skip party_size
rec:   .skip 64
back:  .skip 64

.text
# build character i: xp = i * 100000 + 7; hp_max = 65535 - i * 3000; hp_cur = 0 for every 5th, else (i * 7919) & 0xFFFF
make_record:                        # edi = i  ->  fills rec
    lea   r8, [rip + rec]
    mov   ecx, 52
    xor   eax, eax
    mov   r9, rdi
    mov   rdi, r8
    rep stosb
    mov   edi, r9d
    imul  eax, edi, 100000
    add   eax, 7
    mov   [r8 + character.xp], eax
    imul  eax, edi, 3000
    mov   edx, 65535
    sub   edx, eax
    mov   [r8 + character.hp_max], dx
    mov   eax, edi
    xor   edx, edx
    mov   ecx, 5
    div   ecx
    test  edx, edx
    jz    .Lmake_record_zero
    imul  eax, edi, 7919
    and   eax, 0xFFFF
    mov   [r8 + character.hp_cur], ax
    jmp   .Lmake_record_rest
.Lmake_record_zero:
    mov   word ptr [r8 + character.hp_cur], 0
.Lmake_record_rest:
    mov   byte ptr [r8 + character.name_len], 3
    mov   byte ptr [r8 + character.name], 'A'
    add   dil, 'a'
    mov   [r8 + character.name + 1], dil
    mov   byte ptr [r8 + character.name + 2], 'x'
    mov   byte ptr [r8 + character.level], 1
    mov   [r8 + character.scores], dil
    ret

print_hp:                           # "hp CUR/MAX"
    push  rbx
    say   l_hp
    lea   rdi, [rip + party]
    call  party_total_hp
    mov   edi, eax
    call  write_num
    say   l_slash
    lea   rdi, [rip + party]
    call  party_total_max_hp
    mov   edi, eax
    call  write_num
    say   l_nl
    pop   rbx
    ret

_start:
    lea   rdi, [rip + party]
    call  party_init
    xor   ebx, ebx
.L_start_build:
    mov   edi, ebx
    call  make_record
    lea   rdi, [rip + party]
    lea   rsi, [rip + rec]
    call  party_push
    inc   ebx
    cmp   ebx, offset N
    jb    .L_start_build
    say   l_xp
    lea   rdi, [rip + party]
    call  party_total_xp
    mov   edi, eax
    call  write_num
    say   l_nl
    call  print_hp
    # gather every character back and compare it with the record it was built from
    xor   ebx, ebx
.L_start_round:
    mov   edi, ebx
    call  make_record
    lea   rdi, [rip + party]
    mov   esi, ebx
    lea   rdx, [rip + back]
    call  party_get
    lea   rsi, [rip + rec]
    lea   rdi, [rip + back]
    xor   ecx, ecx
.L_start_cmp:                       # compare the 49 bytes that are stored (the record's padding is not)
    mov   al, [rsi + rcx]
    cmp   al, [rdi + rcx]
    jne   .L_start_round_bad
    inc   ecx
    cmp   ecx, 49
    jb    .L_start_cmp
    inc   ebx
    cmp   ebx, offset N
    jb    .L_start_round
    say   l_round
    jmp   .L_start_bulk
.L_start_round_bad:
    say   l_bad
.L_start_bulk:
    say   l_heal
    lea   rdi, [rip + party]
    call  party_heal_all
    call  print_hp
    xor   ebx, ebx
.L_start_hurt:
    say   l_hurt
    lea   edi, [rbx + 1]
    call  write_num
    say   l_colon
    lea   rdi, [rip + party]
    call  party_hurt_all
    call  print_hp
    inc   ebx
    cmp   ebx, 3
    jb    .L_start_hurt
    lea   rdi, [rip + party]
    call  party_free
    mov   eax, 60
    xor   edi, edi
    syscall
