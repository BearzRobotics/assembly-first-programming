# hashquality.asm - what does a hash function do to a table? (Chapter 17)
#
# Inserts the N keys "key0", "key1", ... "key(N-1)" into the hash index, using the hash function chosen at assembly time
# (--defsym HASH=0, 1, or 2), and then draws how far each entry ended up from its home slot:
#     HASH=0  FNV-1a: XOR a byte, multiply by a prime
#     HASH=1  the SUM of the bytes (a terrible hash: "key12" and "key21" have the same sum)
#     HASH=2  h = h * 31 + byte (the classic Java and Python-2 style hash; decent, but its low bits are weak on short digit strings)
# Nothing here reads the keys again: only the stored hashes matter, so the table is given a dummy key comparison.
# Build: make    Run: ./hashq_0
.intel_syntax noprefix

.globl _start
.include "io.inc"
.include "hash.inc"

.ifndef HASH
.equ HASH, 0
.endif
.ifndef N
.equ N, 1000
.endif

.data
.if HASH == 0
defstr m_name, "hash function: FNV-1a\n"
.elseif HASH == 1
defstr m_name, "hash function: sum of the bytes\n"
.else
defstr m_name, "hash function: h * 31 + byte\n"
.endif
defstr m_keys, " keys in "
defstr m_slots, " slots (load "
defstr m_pct, "%)\n"
defstr m_disp, "displacement "
defstr m_colon, ": "
defstr m_space, " "
defstr m_bar, "#"
defstr m_nl, "\n"
defstr m_longest, "longest displacement: "
defstr m_avg, "average displacement: "
defstr m_dot, "."
defstr m_zero, "0"
defstr m_note, "(a displacement of 15 means 15 or more)\n"

.bss
h:      .skip hmap_size
hist:   .skip 64
kb:     .skip 16

.text
# never_eq: the table is only ever inserted into here, so its key comparison is never called
never_eq:
    xor   eax, eax
    ret

# make_key(edi = i) -> rax = address of the key text, rdx = its length ("key" followed by i in decimal)
make_key:
    lea   r8, [rip + kb]
    mov   byte ptr [r8], 'k'
    mov   byte ptr [r8 + 1], 'e'
    mov   byte ptr [r8 + 2], 'y'
    sub   rsp, 16
    lea   rsi, [rsp + 16]           # build the digits backwards below rsp + 16
    mov   eax, edi
    mov   ecx, 10
.Lmake_key_digit:
    xor   edx, edx
    div   ecx
    add   dl, '0'
    dec   rsi
    mov   [rsi], dl
    test  eax, eax
    jnz   .Lmake_key_digit
    lea   rcx, [rsp + 16]
    sub   rcx, rsi                  # the number of digits
    lea   rdi, [r8 + 3]
    mov   rdx, rcx
    add   rdx, 3                    # the total length
    cld
    rep movsb
    add   rsp, 16
    mov   rax, r8
    ret

# key_hash(rdi = text, rsi = length) -> eax
key_hash:
.if HASH == 0
    jmp   hash_fnv1a
.elseif HASH == 1
    xor   eax, eax
    xor   ecx, ecx
.Lkey_hash_sum:
    cmp   rcx, rsi
    jae   .Lkey_hash_done
    movzx edx, byte ptr [rdi + rcx]
    add   eax, edx
    inc   rcx
    jmp   .Lkey_hash_sum
.else
    xor   eax, eax
    xor   ecx, ecx
.Lkey_hash_31:
    cmp   rcx, rsi
    jae   .Lkey_hash_done
    movzx edx, byte ptr [rdi + rcx]
    imul  eax, eax, 31
    add   eax, edx
    inc   rcx
    jmp   .Lkey_hash_31
.endif
.Lkey_hash_done:
    ret

_start:
    mov   rdi, offset h
    lea   rsi, [rip + never_eq]
    xor   edx, edx
    call  hmap_init
    xor   ebx, ebx
.L_start_insert:
    mov   edi, ebx
    call  make_key
    mov   rdi, rax
    mov   rsi, rdx
    call  key_hash
    mov   rdi, offset h
    mov   esi, eax
    mov   edx, ebx
    call  hmap_insert
    inc   ebx
    cmp   ebx, offset N
    jb    .L_start_insert
    say   m_name
    mov   edi, [rip + h + hmap.count]
    call  write_num
    say   m_keys
    mov   r12d, [rip + h + hmap.mask]
    inc   r12d                      # the number of slots
    mov   edi, r12d
    call  write_num
    say   m_slots
    mov   eax, [rip + h + hmap.count]
    imul  eax, eax, 100
    xor   edx, edx
    div   r12d
    mov   edi, eax
    call  write_num
    say   m_pct
# the histogram, scaled so that the longest bar is 40 columns
    mov   rdi, offset h
    lea   rsi, [rip + hist]
    call  hmap_displacements
    mov   r13d, eax                 # the largest displacement
    xor   r14d, r14d                # the largest count
    xor   ecx, ecx
    lea   rsi, [rip + hist]
.L_start_max:
    cmp   [rsi + rcx*4], r14d
    jbe   .L_start_max_next
    mov   r14d, [rsi + rcx*4]
.L_start_max_next:
    inc   ecx
    cmp   ecx, 16
    jb    .L_start_max
    xor   ebx, ebx
.L_start_row:
    cmp   ebx, r13d
    ja    .L_start_rows_done
    cmp   ebx, 15
    ja    .L_start_rows_done
    say   m_disp
    mov   edi, ebx
    mov   esi, 2
    call  write_num_pad
    say   m_colon
    lea   rax, [rip + hist]
    mov   r15d, [rax + rbx*4]
    mov   edi, r15d
    mov   esi, 5
    call  write_num_pad
    say   m_space
    mov   eax, r15d
    imul  eax, eax, 40
    add   eax, r14d
    dec   eax
    xor   edx, edx
    div   r14d                      # ceil(count * 40 / largest count), 0 when the count is 0
    mov   ebp, eax
.L_start_bar:
    test  ebp, ebp
    jz    .L_start_bar_done
    say   m_bar
    dec   ebp
    jmp   .L_start_bar
.L_start_bar_done:
    say   m_nl
    inc   ebx
    jmp   .L_start_row
.L_start_rows_done:
    say   m_note
    say   m_longest
    mov   edi, r13d
    call  write_num
    say   m_nl
# the exact average displacement, from the slots (the histogram stops at 15)
    xor   r8d, r8d                  # the total
    xor   ecx, ecx
    mov   r9, [rip + h + hmap.slots]
    mov   r10d, [rip + h + hmap.mask]
.L_start_total:
    mov   rax, [r9 + rcx*8]
    inc   ecx
    test  rax, rax
    jz    .L_start_total_next
    mov   edx, ecx
    dec   edx
    mov   r11d, eax
    and   r11d, r10d
    sub   edx, r11d
    and   edx, r10d
    add   r8, rdx
.L_start_total_next:
    cmp   ecx, r12d
    jb    .L_start_total
    say   m_avg
    mov   rax, r8
    imul  rax, rax, 100
    xor   edx, edx
    mov   ecx, [rip + h + hmap.count]
    div   rcx                       # the average times 100
    mov   r8d, eax
    xor   edx, edx
    mov   eax, r8d
    mov   ecx, 100
    div   ecx
    mov   r9d, edx                  # hundredths
    mov   edi, eax
    call  write_num
    say   m_dot
    cmp   r9d, 10
    jae   .L_start_two
    say   m_zero
.L_start_two:
    mov   edi, r9d
    call  write_num
    say   m_nl
    mov   eax, 60
    xor   edi, edi
    syscall
