; vec_test.asm - tests for the growable array (lib/vec_functions.inc). Prints "ok" or "FAIL" for each promise.
; Build: make    Run: ./vec_test
default rel
global _start
%include "io.inc"
%include "vec.inc"

section .data
defstr ok_text,  "ok    "
defstr bad_text, "FAIL  "
defstr t1,  "100 pushes: length 100, capacity 128 (4, 8, 16, ... doubling)", 10
defstr t2,  "elements come back in the order they were pushed", 10
defstr t3,  "get with an index past the end returns 0", 10
defstr t4,  "pop returns the last element; pop with no destination discards it", 10
defstr t5,  "remove(0) slides everything down: 2, 3, 4, ...", 10
defstr t6,  "removing the last element works; removing past the end fails", 10
defstr t7,  "insert(0, x) puts x first and slides the rest up, in order", 10
defstr t8,  "insert(length, x) appends", 10
defstr t9,  "insert past the end fails and changes nothing", 10
defstr t10, "insert in the middle keeps both halves in order", 10
defstr t11, "52-byte records: push, get, remove, and insert copy whole records", 10
defstr t12, "pop on an empty vec returns 0", 10
defstr t13, "vec_free empties the vec; it can be used again", 10

section .bss
v:       resb vec_size              ; a vec of dwords
w:       resb vec_size              ; a vec of 52-byte records
scratch: resd 1
rec:     resb 52
rec2:    resb 52

section .text
; report(eax = pass flag, rdi = text, esi = length)
report:
    push  r12
    push  r13
    mov   r12, rdi
    mov   r13d, esi
    test  eax, eax
    jz    .bad
    say   ok_text
    jmp   .rest
.bad:
    say   bad_text
.rest:
    mov   rdi, r12
    mov   esi, r13d
    call  write_buf
    pop   r13
    pop   r12
    ret

%macro result 1
    mov   rdi, %1
    mov   esi, %1_len
    call  report
%endmacro

; push_num(edi = value): push one dword onto v
push_num:
    mov   [scratch], edi
    mov   rdi, v
    mov   rsi, scratch
    jmp   vec_push

; seq_is(esi = first value, edx = count) -> eax = 1 if v holds exactly first, first+1, ..., first+count-1
seq_is:
    cmp   edx, [v + vec.len]
    jne   .no
    xor   ecx, ecx
.next:
    cmp   ecx, edx
    jae   .yes
    mov   rax, [v + vec.data]
    mov   r8d, [rax + rcx*4]
    lea   r9d, [rsi + rcx]
    cmp   r8d, r9d
    jne   .no
    inc   ecx
    jmp   .next
.yes:
    mov   eax, 1
    ret
.no:
    xor   eax, eax
    ret

_start:
    mov   rdi, v
    mov   esi, 4
    call  vec_init
    ; t1, t2
    mov   ebx, 1
.fill:
    mov   edi, ebx
    call  push_num
    test  rax, rax
    jz    .oom
    inc   ebx
    cmp   ebx, 100
    jbe   .fill
    mov   eax, 1
    cmp   dword [v + vec.len], 100
    je    .l1
    xor   eax, eax
.l1:
    cmp   dword [v + vec.cap], 128
    je    .l2
    xor   eax, eax
.l2:
    result t1
    mov   esi, 1
    mov   edx, 100
    call  seq_is
    result t2
    ; t3
    mov   rdi, v
    mov   esi, 100
    call  vec_get
    test  rax, rax
    sete  al
    movzx eax, al
    result t3
    ; t4
    mov   rdi, v
    mov   rsi, scratch
    call  vec_pop
    mov   ebx, eax
    cmp   dword [scratch], 100
    sete  al
    and   bl, al
    mov   rdi, v
    xor   esi, esi
    call  vec_pop
    and   bl, al
    cmp   dword [v + vec.len], 98
    sete  al
    and   bl, al
    movzx eax, bl
    result t4
    ; t5: remove(0): now 2..98
    mov   rdi, v
    xor   esi, esi
    call  vec_remove
    mov   ebx, eax
    mov   esi, 2
    mov   edx, 97
    call  seq_is
    and   eax, ebx
    result t5
    ; t6: remove last (index 96), then index 96 is out of range
    mov   rdi, v
    mov   esi, 96
    call  vec_remove
    mov   ebx, eax
    mov   rdi, v
    mov   esi, 96
    call  vec_remove
    xor   eax, 1
    and   ebx, eax
    mov   esi, 2
    mov   edx, 96
    call  seq_is
    and   eax, ebx
    result t6
    ; t7: insert(0, 777): 777, 2, 3, ...
    mov   dword [scratch], 777
    mov   rdi, v
    xor   esi, esi
    mov   rdx, scratch
    call  vec_insert
    mov   ebx, 1
    test  rax, rax
    jnz   .t7a
    xor   ebx, ebx
.t7a:
    mov   rax, [v + vec.data]
    cmp   dword [rax], 777
    je    .t7b
    xor   ebx, ebx
.t7b:
    cmp   dword [v + vec.len], 97
    je    .t7c
    xor   ebx, ebx
.t7c:
    mov   rax, [v + vec.data]       ; elements 1.. must be 2, 3, ...
    xor   ecx, ecx
.t7d:
    lea   edx, [rcx + 2]
    cmp   [rax + rcx*4 + 4], edx
    je    .t7e
    xor   ebx, ebx
.t7e:
    inc   ecx
    cmp   ecx, 96
    jb    .t7d
    mov   eax, ebx
    result t7
    ; t8: append with insert(length, 888)
    mov   dword [scratch], 888
    mov   rdi, v
    mov   esi, [v + vec.len]
    mov   rdx, scratch
    call  vec_insert
    mov   rcx, [v + vec.data]
    mov   edx, [v + vec.len]
    cmp   dword [rcx + rdx*4 - 4], 888
    sete  cl
    cmp   edx, 98
    sete  dl
    and   cl, dl
    test  rax, rax
    setnz al
    and   al, cl
    movzx eax, al
    result t8
    ; t9: insert past the end
    mov   rdi, v
    mov   esi, 99
    mov   rdx, scratch
    call  vec_insert
    mov   ebx, eax
    cmp   dword [v + vec.len], 98
    sete  al
    xor   ebx, 1
    and   al, bl
    movzx eax, al
    result t9
    ; t10: insert 555 at index 10; the old elements 10.. move to 11..
    mov   rax, [v + vec.data]
    mov   r12d, [rax + 10*4]        ; the element that is at index 10 now
    mov   r13d, [rax + 9*4]
    mov   dword [scratch], 555
    mov   rdi, v
    mov   esi, 10
    mov   rdx, scratch
    call  vec_insert
    mov   rax, [v + vec.data]
    mov   ebx, 1
    cmp   [rax + 9*4], r13d
    je    .t10a
    xor   ebx, ebx
.t10a:
    cmp   dword [rax + 10*4], 555
    je    .t10b
    xor   ebx, ebx
.t10b:
    cmp   [rax + 11*4], r12d
    je    .t10c
    xor   ebx, ebx
.t10c:
    cmp   dword [v + vec.len], 99
    je    .t10d
    xor   ebx, ebx
.t10d:
    mov   eax, ebx
    result t10
    ; t11: 52-byte records. record number k is 52 bytes, all equal to k.
    mov   rdi, w
    mov   esi, 52
    call  vec_init
    xor   ebx, ebx
.mkrec:
    mov   rdi, rec
    mov   eax, ebx
    mov   ecx, 52
    rep stosb                       ; fill the record with the byte k
    mov   rdi, w
    mov   rsi, rec
    call  vec_push
    test  rax, rax
    jz    .oom
    inc   ebx
    cmp   ebx, 20
    jb    .mkrec
    mov   rdi, w
    mov   esi, 5
    call  vec_remove                ; records are now 0 1 2 3 4 6 7 ... 19
    mov   rdi, rec2
    mov   eax, 99
    mov   ecx, 52
    rep stosb
    mov   rdi, w
    mov   esi, 2
    mov   rdx, rec2
    call  vec_insert                ; records are now 0 1 99 2 3 4 6 ...
    mov   ebx, 1
    mov   r12, [w + vec.data]
    ; expected first bytes at index 0..: 0 1 99 2 3 4 6 7 8 ... 19
    xor   r13d, r13d                ; index
    xor   r14d, r14d                ; next normal value
.chk:
    mov   eax, r14d
    cmp   r13d, 2
    jne   .norm
    mov   eax, 99
    jmp   .cmp
.norm:
    cmp   eax, 5
    jne   .cmp
    mov   eax, 6                    ; 5 was removed
    mov   r14d, 6
.cmp:
    imul  edx, r13d, 52
    movzx ecx, byte [r12 + rdx]     ; first byte
    cmp   ecx, eax
    je    .last
    xor   ebx, ebx
.last:
    movzx ecx, byte [r12 + rdx + 51]    ; last byte: the WHOLE record was copied
    cmp   ecx, eax
    je    .adv
    xor   ebx, ebx
.adv:
    cmp   r13d, 2
    je    .skip_norm
    inc   r14d
.skip_norm:
    inc   r13d
    cmp   r13d, 20
    jb    .chk
    cmp   dword [w + vec.len], 20
    je    .t11done
    xor   ebx, ebx
.t11done:
    mov   eax, ebx
    result t11
    ; t12, t13
    mov   rdi, w
    call  vec_free
    mov   rdi, w
    xor   esi, esi
    call  vec_pop
    xor   eax, 1                    ; pop on empty must return 0
    result t12
    mov   ebx, 1
    cmp   qword [w + vec.data], 0
    je    .f1
    xor   ebx, ebx
.f1:
    cmp   dword [w + vec.len], 0
    je    .f2
    xor   ebx, ebx
.f2:
    mov   rdi, w
    mov   rsi, rec
    call  vec_push                  ; reuse after free
    test  rax, rax
    jnz   .f3
    xor   ebx, ebx
.f3:
    cmp   dword [w + vec.len], 1
    je    .f4
    xor   ebx, ebx
.f4:
    mov   eax, ebx
    result t13
    mov   rdi, v
    call  vec_free
    mov   rdi, w
    call  vec_free
    mov   eax, 60
    xor   edi, edi
    syscall
.oom:
    mov   eax, 60
    mov   edi, 2
    syscall
