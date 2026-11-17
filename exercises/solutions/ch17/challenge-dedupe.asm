# challenge-dedupe.asm - Chapter 17 independent challenge: print every DISTINCT input line the first time it appears (a set of strings).
#   printf 'b\na\nb\nc\na\n' | ./dedupe        prints   b  a  c   and then   -- 5 lines, 3 distinct
# Like awk '!seen[$0]++', but written out. The design is the chapter's: the lines live in a COLUMN (a byte pool, plus a vec of
# {offset, length} entries) and the hash table is only an INDEX of row numbers. A line longer than 100 bytes is cut to its first 100.
# The pool is a vec of bytes that MOVES when it grows, so the key comparison finds the bytes by offset every time (an index, not a pointer).
.intel_syntax noprefix

.globl _start
.include "io.inc"
.include "hash.inc"
.include "vec.inc"

.equ LINE_MAX, 100

.data
defstr m_dash, "-- "
defstr m_lines, " lines, "
defstr m_distinct, " distinct\n"
defstr m_nl, "\n"

.bss
store:  .skip 2 * vec_size          # [store] = the byte pool, [store + vec_size] = the entries (8 bytes each: offset, length)
h:      .skip hmap_size
line:   .skip 128

.text
# lines_eq(rdi = store, esi = row, rdx = key, ecx = length) -> eax = 1 if that row's line equals the key
lines_eq:
    mov   eax, esi
    mov   r8, [rdi + vec_size + vec.data]
    lea   r8, [r8 + rax*8]          # the entry: dword offset, dword length
    cmp   [r8 + 4], ecx
    jne   .Llines_eq_no
    mov   r9d, [r8]
    add   r9, [rdi + vec.data]      # where that line starts in the pool
    xor   r10d, r10d
.Llines_eq_next:
    cmp   r10d, ecx
    jae   .Llines_eq_yes
    mov   al, [r9 + r10]
    cmp   al, [rdx + r10]
    jne   .Llines_eq_no
    inc   r10d
    jmp   .Llines_eq_next
.Llines_eq_yes:
    mov   eax, 1
    ret
.Llines_eq_no:
    xor   eax, eax
    ret

# add_line(rdi = text, esi = length, edx = hash) -> eax = 1, or 0 if out of memory (the pool and the entries are put back as they were)
add_line:
    push  rbp
    mov   rbp, rsp
    push  rbx
    push  r12
    push  r13
    push  r14
    push  r15
    sub   rsp, 24                   # [rsp] = a new entry (offset, length)
    mov   rbx, rdi
    mov   r12d, esi
    mov   r13d, edx
    mov   r14d, [rip + store + vec.len]     # the pool length before: the new line's offset
    xor   r15d, r15d
.Ladd_line_byte:
    cmp   r15d, r12d
    jae   .Ladd_line_bytes_done
    lea   rsi, [rbx + r15]
    mov   rdi, offset store
    call  vec_push
    test  rax, rax
    jz    .Ladd_line_fail
    inc   r15d
    jmp   .Ladd_line_byte
.Ladd_line_bytes_done:
    mov   [rsp], r14d
    mov   [rsp + 4], r12d
    mov   rdi, offset store + vec_size
    lea   rsi, [rsp]
    call  vec_push
    test  rax, rax
    jz    .Ladd_line_fail
    mov   rdi, offset h
    mov   esi, r13d
    mov   edx, [rip + store + vec_size + vec.len]
    dec   edx                       # the row of the entry just pushed
    call  hmap_insert
    test  eax, eax
    jnz   .Ladd_line_out
    mov   rdi, offset store + vec_size
    xor   esi, esi
    call  vec_pop                   # the index could not grow: take the entry off again, then the bytes
.Ladd_line_fail:
    mov   [rip + store + vec.len], r14d    # the pool is as long as before (the pushed bytes are simply forgotten)
    xor   eax, eax
.Ladd_line_out:
    add   rsp, 24
    pop   r15
    pop   r14
    pop   r13
    pop   r12
    pop   rbx
    pop   rbp
    ret

_start:
    mov   rdi, offset store
    mov   esi, 1
    call  vec_init
    mov   rdi, offset store + vec_size
    mov   esi, 8
    call  vec_init
    mov   rdi, offset h
    lea   rsi, [rip + lines_eq]
    mov   rdx, offset store
    call  hmap_init
    xor   r13d, r13d                # lines read
    xor   r14d, r14d                # distinct lines
.L_start_read:
    mov   rdi, offset line
    mov   esi, LINE_MAX
    call  read_line
    cmp   rax, -1
    je    .L_start_report
    mov   r12, rax                  # this line's length
    inc   r13d
    mov   rdi, offset line
    mov   rsi, r12
    call  hash_fnv1a
    mov   r15d, eax
    mov   rdi, offset h
    mov   esi, r15d
    mov   rdx, offset line
    mov   ecx, r12d
    call  hmap_find
    cmp   rax, -1
    jne   .L_start_read             # seen before: print nothing
    mov   rdi, offset line
    mov   esi, r12d
    mov   edx, r15d
    call  add_line
    test  eax, eax
    jz    .L_start_read             # out of memory: the line is not remembered and not printed
    inc   r14d
    mov   rdi, offset line
    mov   rsi, r12
    call  write_buf
    say   m_nl
    jmp   .L_start_read
.L_start_report:
    say   m_dash
    mov   edi, r13d
    call  write_num
    say   m_lines
    mov   edi, r14d
    call  write_num
    say   m_distinct
    mov   eax, 60
    xor   edi, edi
    syscall
