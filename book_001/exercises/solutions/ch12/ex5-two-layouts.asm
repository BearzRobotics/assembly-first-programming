# Exercise 5 (Chapter 12): the same N characters in two layouts, and how many 64-byte cache lines
# a "total the hit points" loop reads in each. hp_cur of character i is 10 + i in both layouts.
#   array of records: the hp_cur of record i is at   records + i*character_size + character.hp_cur
#   one column:       the hp of character i is at    hp_column + i*2
# Build:  llvm-mc ... --defsym N=16 ...   (N defaults to 3, the exercise's number)
.intel_syntax noprefix

.globl _start
.include "io.inc"
.include "character.inc"

.ifndef N
.set N, 3
.endif

.data
.balign 64
records:   .fill N * character_size, 1, 0
.balign 64
hp_column: .fill N * 2, 1, 0
defstr a, "records: total "
defstr b, "columns: total "
defstr c, ", lines read "
defstr nl, "\n"

.text
# fill(): the same values in both layouts
fill:
    xor   ecx, ecx
1:  lea   eax, [rcx + 10]
    imul  rdx, rcx, character_size
    lea   rsi, [rip + records]
    mov   [rsi + rdx + character.hp_cur], ax
    lea   rsi, [rip + hp_column]
    mov   [rsi + rcx*2], ax
    inc   ecx
    cmp   ecx, offset N
    jb    1b
    ret

# total_records() -> eax = total hp_cur, edx = number of distinct 64-byte lines read
total_records:
    xor   eax, eax
    xor   ecx, ecx
    mov   r8, -1                    # last line seen
    xor   edx, edx                  # lines
    lea   rsi, [rip + records]
1:  imul  r9, rcx, character_size
    lea   r10, [rsi + r9 + character.hp_cur]
    movzx r11d, word ptr [r10]
    add   eax, r11d
    shr   r10, 6                    # the line number of this read
    cmp   r10, r8
    je    2f
    inc   edx
    mov   r8, r10
2:  inc   ecx
    cmp   ecx, offset N
    jb    1b
    ret

# total_column() -> eax = total, edx = distinct lines read
total_column:
    xor   eax, eax
    xor   ecx, ecx
    mov   r8, -1
    xor   edx, edx
    lea   rsi, [rip + hp_column]
1:  lea   r10, [rsi + rcx*2]
    movzx r11d, word ptr [r10]
    add   eax, r11d
    shr   r10, 6
    cmp   r10, r8
    je    2f
    inc   edx
    mov   r8, r10
2:  inc   ecx
    cmp   ecx, offset N
    jb    1b
    ret

_start:
    call  fill
    call  total_records
    mov   ebx, edx
    mov   r12d, eax
    say   a
    mov   edi, r12d
    call  write_num
    say   c
    mov   edi, ebx
    call  write_num
    say   nl
    call  total_column
    mov   ebx, edx
    mov   r12d, eax
    say   b
    mov   edi, r12d
    call  write_num
    say   c
    mov   edi, ebx
    call  write_num
    say   nl
    mov   eax, 60
    xor   edi, edi
    syscall
