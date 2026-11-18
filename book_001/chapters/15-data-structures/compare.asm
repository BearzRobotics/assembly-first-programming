# compare.asm - the same job with an ARRAY (vec) and with a LINKED LIST, to see what each is good at.
# Build four programs from this one file:   make compare_arrays_front  compare_list_front  compare_arrays_index  compare_list_index
#   MODE 0: build by inserting N numbers at the FRONT of an array     (every insert slides all the others up)
#   MODE 1: build by inserting N numbers at the FRONT of a list       (every insert is two stores)
#   MODE 2: build an array, then add up its elements BY INDEX         (index i: one multiplication)
#   MODE 3: build a list,  then add up its elements BY INDEX          (index i: follow i links)
# Each prints the length and a checksum, so you can see that the work was really done.
# Run with   time ./compare_...   (N is set with  make N=20000)
.intel_syntax noprefix

.globl _start
.include "io.inc"
.include "vec.inc"

.ifndef N
.equ N, 20000
.endif
.ifndef MODE
.equ MODE, 0
.endif

.data
defstr m_len, "length "
defstr m_sum, ", checksum "
defstr m_nl, "\n"

.bss
v:      .skip vec_size
scratch: .skip 4

.text
# print_result(edi = length, esi = checksum)
print_result:
    push  rbx
    mov   ebx, esi
    push  rdi
    say   m_len
    pop   rdi
    call  write_num
    say   m_sum
    mov   edi, ebx
    call  write_num
    say   m_nl
    pop   rbx
    ret

_start:
.if MODE == 0 || MODE == 2
    mov   rdi, offset v
    mov   esi, 4
    call  vec_init
    xor   ebx, ebx
.L_start_build:
    mov   [rip + scratch], ebx
    mov   rdi, offset v
.if MODE == 0
    xor   esi, esi                  # index 0: the front
    mov   rdx, offset scratch
    call  vec_insert
.else
    mov   rsi, offset scratch
    call  vec_push
.endif
    inc   ebx
    cmp   ebx, offset N
    jb    .L_start_build
.if MODE == 2
    xor   r12d, r12d                # checksum
    xor   ebx, ebx
.L_start_sum:
    mov   rdi, offset v
    mov   esi, ebx
    call  vec_get                   # element i, by index
    add   r12d, [rax]
    inc   ebx
    cmp   ebx, offset N
    jb    .L_start_sum
.else
    mov   r12d, [rip + v + vec.data]
    mov   rax, [rip + v + vec.data]
    mov   r12d, [rax]               # checksum: just the first element (N - 1)
.endif
    mov   edi, [rip + v + vec.len]
    mov   esi, r12d
    call  print_result
.else
# ---- lists: nodes are 16 bytes {next, value}, handed out one after another from one big block
    mov   edi, N * 16
    call  mem_alloc
    mov   r13, rax                  # the next unused node
    xor   r14d, r14d                # head of the list
    xor   ebx, ebx
.L_start_build:
    mov   [r13], r14                # node.next = old head
    mov   [r13 + 8], ebx            # node.value = i
    mov   r14, r13                  # the new node is the head
    add   r13, 16
    inc   ebx
    cmp   ebx, offset N
    jb    .L_start_build
.if MODE == 3
    xor   r12d, r12d
    xor   ebx, ebx
.L_start_sum:
    mov   rax, r14                  # element i, by index: start at the head and follow i links
    mov   ecx, ebx
    test  ecx, ecx
    jz    .L_start_got
.L_start_follow:
    mov   rax, [rax]
    dec   ecx
    jnz   .L_start_follow
.L_start_got:
    add   r12d, [rax + 8]
    inc   ebx
    cmp   ebx, offset N
    jb    .L_start_sum
.else
    mov   r12d, [r14 + 8]           # checksum: the first node's value (N - 1)
.endif
    mov   edi, offset N
    mov   esi, r12d
    call  print_result
.endif
    mov   eax, 60
    xor   edi, edi
    syscall
