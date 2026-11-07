# vec_test.asm - tests for the growable array (lib/vec_functions.inc). Prints "ok" or "FAIL" for each promise.
# Build: make    Run: ./vec_test
.intel_syntax noprefix

.globl _start
.include "io.inc"
.include "vec.inc"

.data
defstr ok_text, "ok    "
defstr bad_text, "FAIL  "
defstr t1, "100 pushes: length 100, capacity 128 (4, 8, 16, ... doubling)\n"
defstr t2, "elements come back in the order they were pushed\n"
defstr t3, "get with an index past the end returns 0\n"
defstr t4, "pop returns the last element; pop with no destination discards it\n"
defstr t5, "remove(0) slides everything down: 2, 3, 4, ...\n"
defstr t6, "removing the last element works; removing past the end fails\n"
defstr t7, "insert(0, x) puts x first and slides the rest up, in order\n"
defstr t8, "insert(length, x) appends\n"
defstr t9, "insert past the end fails and changes nothing\n"
defstr t10, "insert in the middle keeps both halves in order\n"
defstr t11, "52-byte records: push, get, remove, and insert copy whole records\n"
defstr t12, "pop on an empty vec returns 0\n"
defstr t13, "vec_free empties the vec; it can be used again\n"

.bss
v:      .skip vec_size              # a vec of dwords
w:      .skip vec_size              # a vec of 52-byte records
scratch: .skip 4
rec:    .skip 52
rec2:   .skip 52

.text
# report(eax = pass flag, rdi = text, esi = length)
report:
    push  r12
    push  r13
    mov   r12, rdi
    mov   r13d, esi
    test  eax, eax
    jz    .Lreport_bad
    say   ok_text
    jmp   .Lreport_rest
.Lreport_bad:
    say   bad_text
.Lreport_rest:
    mov   rdi, r12
    mov   esi, r13d
    call  write_buf
    pop   r13
    pop   r12
    ret

.macro result name
    mov   rdi, offset \name
    mov   esi, offset \name\()_len
    call  report
.endm

# push_num(edi = value): push one dword onto v
push_num:
    mov   [rip + scratch], edi
    mov   rdi, offset v
    mov   rsi, offset scratch
    jmp   vec_push

# seq_is(esi = first value, edx = count) -> eax = 1 if v holds exactly first, first+1, ..., first+count-1
seq_is:
    cmp   edx, [rip + v + vec.len]
    jne   .Lseq_is_no
    xor   ecx, ecx
.Lseq_is_next:
    cmp   ecx, edx
    jae   .Lseq_is_yes
    mov   rax, [rip + v + vec.data]
    mov   r8d, [rax + rcx*4]
    lea   r9d, [rsi + rcx]
    cmp   r8d, r9d
    jne   .Lseq_is_no
    inc   ecx
    jmp   .Lseq_is_next
.Lseq_is_yes:
    mov   eax, 1
    ret
.Lseq_is_no:
    xor   eax, eax
    ret

_start:
    mov   rdi, offset v
    mov   esi, 4
    call  vec_init
# t1, t2
    mov   ebx, 1
.L_start_fill:
    mov   edi, ebx
    call  push_num
    test  rax, rax
    jz    .L_start_oom
    inc   ebx
    cmp   ebx, 100
    jbe   .L_start_fill
    mov   eax, 1
    cmp   dword ptr [rip + v + vec.len], 100
    je    .L_start_l1
    xor   eax, eax
.L_start_l1:
    cmp   dword ptr [rip + v + vec.cap], 128
    je    .L_start_l2
    xor   eax, eax
.L_start_l2:
    result t1
    mov   esi, 1
    mov   edx, 100
    call  seq_is
    result t2
# t3
    mov   rdi, offset v
    mov   esi, 100
    call  vec_get
    test  rax, rax
    sete  al
    movzx eax, al
    result t3
# t4
    mov   rdi, offset v
    mov   rsi, offset scratch
    call  vec_pop
    mov   ebx, eax
    cmp   dword ptr [rip + scratch], 100
    sete  al
    and   bl, al
    mov   rdi, offset v
    xor   esi, esi
    call  vec_pop
    and   bl, al
    cmp   dword ptr [rip + v + vec.len], 98
    sete  al
    and   bl, al
    movzx eax, bl
    result t4
# t5: remove(0): now 2..98
    mov   rdi, offset v
    xor   esi, esi
    call  vec_remove
    mov   ebx, eax
    mov   esi, 2
    mov   edx, 97
    call  seq_is
    and   eax, ebx
    result t5
# t6: remove last (index 96), then index 96 is out of range
    mov   rdi, offset v
    mov   esi, 96
    call  vec_remove
    mov   ebx, eax
    mov   rdi, offset v
    mov   esi, 96
    call  vec_remove
    xor   eax, 1
    and   ebx, eax
    mov   esi, 2
    mov   edx, 96
    call  seq_is
    and   eax, ebx
    result t6
# t7: insert(0, 777): 777, 2, 3, ...
    mov   dword ptr [rip + scratch], 777
    mov   rdi, offset v
    xor   esi, esi
    mov   rdx, offset scratch
    call  vec_insert
    mov   ebx, 1
    test  rax, rax
    jnz   .L_start_t7a
    xor   ebx, ebx
.L_start_t7a:
    mov   rax, [rip + v + vec.data]
    cmp   dword ptr [rax], 777
    je    .L_start_t7b
    xor   ebx, ebx
.L_start_t7b:
    cmp   dword ptr [rip + v + vec.len], 97
    je    .L_start_t7c
    xor   ebx, ebx
.L_start_t7c:
    mov   rax, [rip + v + vec.data] # elements 1.. must be 2, 3, ...
    xor   ecx, ecx
.L_start_t7d:
    lea   edx, [rcx + 2]
    cmp   [rax + rcx*4 + 4], edx
    je    .L_start_t7e
    xor   ebx, ebx
.L_start_t7e:
    inc   ecx
    cmp   ecx, 96
    jb    .L_start_t7d
    mov   eax, ebx
    result t7
# t8: append with insert(length, 888)
    mov   dword ptr [rip + scratch], 888
    mov   rdi, offset v
    mov   esi, [rip + v + vec.len]
    mov   rdx, offset scratch
    call  vec_insert
    mov   rcx, [rip + v + vec.data]
    mov   edx, [rip + v + vec.len]
    cmp   dword ptr [rcx + rdx*4 - 4], 888
    sete  cl
    cmp   edx, 98
    sete  dl
    and   cl, dl
    test  rax, rax
    setnz al
    and   al, cl
    movzx eax, al
    result t8
# t9: insert past the end
    mov   rdi, offset v
    mov   esi, 99
    mov   rdx, offset scratch
    call  vec_insert
    mov   ebx, eax
    cmp   dword ptr [rip + v + vec.len], 98
    sete  al
    xor   ebx, 1
    and   al, bl
    movzx eax, al
    result t9
# t10: insert 555 at index 10; the old elements 10.. move to 11..
    mov   rax, [rip + v + vec.data]
    mov   r12d, [rax + 10*4]        # the element that is at index 10 now
    mov   r13d, [rax + 9*4]
    mov   dword ptr [rip + scratch], 555
    mov   rdi, offset v
    mov   esi, 10
    mov   rdx, offset scratch
    call  vec_insert
    mov   rax, [rip + v + vec.data]
    mov   ebx, 1
    cmp   [rax + 9*4], r13d
    je    .L_start_t10a
    xor   ebx, ebx
.L_start_t10a:
    cmp   dword ptr [rax + 10*4], 555
    je    .L_start_t10b
    xor   ebx, ebx
.L_start_t10b:
    cmp   [rax + 11*4], r12d
    je    .L_start_t10c
    xor   ebx, ebx
.L_start_t10c:
    cmp   dword ptr [rip + v + vec.len], 99
    je    .L_start_t10d
    xor   ebx, ebx
.L_start_t10d:
    mov   eax, ebx
    result t10
# t11: 52-byte records. record number k is 52 bytes, all equal to k.
    mov   rdi, offset w
    mov   esi, 52
    call  vec_init
    xor   ebx, ebx
.L_start_mkrec:
    mov   rdi, offset rec
    mov   eax, ebx
    mov   ecx, 52
    rep stosb                       # fill the record with the byte k
    mov   rdi, offset w
    mov   rsi, offset rec
    call  vec_push
    test  rax, rax
    jz    .L_start_oom
    inc   ebx
    cmp   ebx, 20
    jb    .L_start_mkrec
    mov   rdi, offset w
    mov   esi, 5
    call  vec_remove                # records are now 0 1 2 3 4 6 7 ... 19
    mov   rdi, offset rec2
    mov   eax, 99
    mov   ecx, 52
    rep stosb
    mov   rdi, offset w
    mov   esi, 2
    mov   rdx, offset rec2
    call  vec_insert                # records are now 0 1 99 2 3 4 6 ...
    mov   ebx, 1
    mov   r12, [rip + w + vec.data]
# expected first bytes at index 0..: 0 1 99 2 3 4 6 7 8 ... 19
    xor   r13d, r13d                # index
    xor   r14d, r14d                # next normal value
.L_start_chk:
    mov   eax, r14d
    cmp   r13d, 2
    jne   .L_start_norm
    mov   eax, 99
    jmp   .L_start_cmp
.L_start_norm:
    cmp   eax, 5
    jne   .L_start_cmp
    mov   eax, 6                    # 5 was removed
    mov   r14d, 6
.L_start_cmp:
    imul  edx, r13d, 52
    movzx ecx, byte ptr [r12 + rdx] # first byte
    cmp   ecx, eax
    je    .L_start_last
    xor   ebx, ebx
.L_start_last:
    movzx ecx, byte ptr [r12 + rdx + 51] # last byte: the WHOLE record was copied
    cmp   ecx, eax
    je    .L_start_adv
    xor   ebx, ebx
.L_start_adv:
    cmp   r13d, 2
    je    .L_start_skip_norm
    inc   r14d
.L_start_skip_norm:
    inc   r13d
    cmp   r13d, 20
    jb    .L_start_chk
    cmp   dword ptr [rip + w + vec.len], 20
    je    .L_start_t11done
    xor   ebx, ebx
.L_start_t11done:
    mov   eax, ebx
    result t11
# t12, t13
    mov   rdi, offset w
    call  vec_free
    mov   rdi, offset w
    xor   esi, esi
    call  vec_pop
    xor   eax, 1                    # pop on empty must return 0
    result t12
    mov   ebx, 1
    cmp   qword ptr [rip + w + vec.data], 0
    je    .L_start_f1
    xor   ebx, ebx
.L_start_f1:
    cmp   dword ptr [rip + w + vec.len], 0
    je    .L_start_f2
    xor   ebx, ebx
.L_start_f2:
    mov   rdi, offset w
    mov   rsi, offset rec
    call  vec_push                  # reuse after free
    test  rax, rax
    jnz   .L_start_f3
    xor   ebx, ebx
.L_start_f3:
    cmp   dword ptr [rip + w + vec.len], 1
    je    .L_start_f4
    xor   ebx, ebx
.L_start_f4:
    mov   eax, ebx
    result t13
    mov   rdi, offset v
    call  vec_free
    mov   rdi, offset w
    call  vec_free
    mov   eax, 60
    xor   edi, edi
    syscall
.L_start_oom:
    mov   eax, 60
    mov   edi, 2
    syscall
