# ex4-maxheap.asm - Chapter 18, guided exercise 4: heap.asm driving a MAX-heap (ex4-pq_functions_max.inc): x pops the LARGEST.
# (Same commands as heap.asm; its text says "smallest" and "largest first" in three places, changed here.)
#   e P V     push priority P with payload V          x         pop the smallest          k         peek at the smallest
#   s         show the array, then the tree it stands for (turned on its side)
#   b N N ..  build a heap from the numbers with ONE call to pq_load (heapify), and say how many comparisons it took
#   B N N ..  build the same heap with one push per number, and say how many comparisons that took
#   o         heapsort a COPY of the heap, smallest first (the heap itself is left alone)
#   c         the comparisons counted so far              l         the layout of an element
# Build: make    Run: printf 'e 5 1\ne 2 7\ne 9 3\ns\nx\nx\n' | ./heap
.intel_syntax noprefix

.globl _start
.include "io.inc"
.include "vec.inc"
.include "ex4-pq_functions_max.inc"     # the max-heap, instead of the library's pq.inc

.equ MAXNUM, 64

.data
defstr m_pushed, "pushed "
defstr m_popped, "popped "
defstr m_smallest, "largest "
defstr m_empty, "empty\n"
defstr m_array, "array:"
defstr m_array_empty, "array: (empty)\n"
defstr m_cmps, "comparisons: "
defstr m_heapify, "heapify: "
defstr m_heapsort, "heapsort: "
defstr m_pushes, "pushes: "
defstr m_elements, " elements, "
defstr m_comparisons, " comparisons\n"
defstr m_sorted, "heapsort, smallest first:"
defstr m_layout, "element: payload at 0 (4 bytes), priority at 4 (4 bytes), 8 bytes in all\n"
defstr m_bad, "bad arguments\n"
defstr m_unknown, "unknown command\n"
defstr m_oom, "out of memory\n"
defstr m_colon, ":"
defstr m_space, " "
defstr m_nl, "\n"
defstr m_indent, "    "

.bss
        .balign 8
q:      .skip vec_size
line:   .skip 1024
nums:   .skip 4 * MAXNUM
elems:  .skip 8 * MAXNUM
pair:   .skip 8

.text
# print_pair(rdi = address of an element): "P:V"
print_pair:
    push  rbx
    mov   rbx, rdi
    mov   edi, [rbx + pq.prio]
    call  write_num
    say   m_colon
    mov   edi, [rbx + pq.payload]
    call  write_num
    pop   rbx
    ret

# print_array(rdi = array, esi = n): " P:V" for each element, then a newline
print_array:
    push  rbx
    push  r12
    push  r13
    mov   rbx, rdi
    mov   r12d, esi
    xor   r13d, r13d
.Lprint_array_next:
    cmp   r13d, r12d
    jae   .Lprint_array_done
    say   m_space
    lea   rdi, [rbx + r13*8]
    call  print_pair
    inc   r13d
    jmp   .Lprint_array_next
.Lprint_array_done:
    say   m_nl
    pop   r13
    pop   r12
    pop   rbx
    ret

# draw(rdi = array, esi = n, edx = index, ecx = depth): the heap turned on its side, RECURSIVE:
# the right child (2i + 2) above, then the node indented by its depth, then the left child (2i + 1) below.
draw:
    push  rbx
    push  r12
    push  r13
    push  r14
    push  r15
    mov   rbx, rdi
    mov   r12d, esi
    mov   r13d, edx
    mov   r14d, ecx
    cmp   r13d, r12d
    jae   .Ldraw_out
    mov   rdi, rbx
    mov   esi, r12d
    lea   edx, [r13*2 + 2]
    lea   ecx, [r14 + 1]
    call  draw
    xor   r15d, r15d
.Ldraw_indent:
    cmp   r15d, r14d
    jae   .Ldraw_node
    say   m_indent
    inc   r15d
    jmp   .Ldraw_indent
.Ldraw_node:
    lea   rdi, [rbx + r13*8]
    call  print_pair
    say   m_nl
    mov   rdi, rbx
    mov   esi, r12d
    lea   edx, [r13*2 + 1]
    lea   ecx, [r14 + 1]
    call  draw
.Ldraw_out:
    pop   r15
    pop   r14
    pop   r13
    pop   r12
    pop   rbx
    ret

# show(): the array, then the tree
show:
    sub   rsp, 8
    mov   esi, [rip + q + vec.len]
    test  esi, esi
    jnz   .Lshow_some
    say   m_array_empty
    jmp   .Lshow_out
.Lshow_some:
    say   m_array
    mov   rdi, [rip + q + vec.data]
    mov   esi, [rip + q + vec.len]
    call  print_array
    mov   rdi, [rip + q + vec.data]
    mov   esi, [rip + q + vec.len]
    xor   edx, edx
    xor   ecx, ecx
    call  draw
.Lshow_out:
    add   rsp, 8
    ret

# parse_numbers(rdi = text, esi = length, rdx = destination (u32s), ecx = capacity) -> eax = how many numbers, or -1 if a token is bad
# Numbers are separated by one or more spaces.
parse_numbers:
    push  rbx
    push  r12
    push  r13
    push  r14
    push  r15
    mov   rbx, rdi
    mov   r12d, esi                 # length
    mov   r13, rdx                  # destination
    mov   r14d, ecx                 # capacity
    xor   r15d, r15d                # position; the count is kept on the stack
    push  0
    sub   rsp, 8
.Lparse_numbers_skip:
    cmp   r15d, r12d
    jae   .Lparse_numbers_done
    cmp   byte ptr [rbx + r15], ' '
    jne   .Lparse_numbers_token
    inc   r15d
    jmp   .Lparse_numbers_skip
.Lparse_numbers_token:
    mov   eax, r15d                 # token start
    mov   ecx, r15d
.Lparse_numbers_end:
    cmp   ecx, r12d
    jae   .Lparse_numbers_have
    cmp   byte ptr [rbx + rcx], ' '
    je    .Lparse_numbers_have
    inc   ecx
    jmp   .Lparse_numbers_end
.Lparse_numbers_have:
    mov   r15d, ecx                 # the next position
    cmp   dword ptr [rsp + 8], r14d
    jae   .Lparse_numbers_bad       # more numbers than room
    lea   rdi, [rbx + rax]
    mov   esi, ecx
    sub   esi, eax                  # token length
    call  parse_uint
    test  edx, edx
    jnz   .Lparse_numbers_bad
    mov   ecx, [rsp + 8]
    mov   [r13 + rcx*4], eax
    inc   dword ptr [rsp + 8]
    jmp   .Lparse_numbers_skip
.Lparse_numbers_bad:
    mov   dword ptr [rsp + 8], -1
.Lparse_numbers_done:
    mov   eax, [rsp + 8]
    add   rsp, 16
    pop   r15
    pop   r14
    pop   r13
    pop   r12
    pop   rbx
    ret

# build(r12 = length of the line, esi = 0 for heapify (pq_load) or 1 for n pushes): the numbers after the command letter
# become priorities, their positions become payloads.
build:
    push  rbx
    push  r13
    push  r14
    mov   ebx, esi
    lea   rdi, [rip + line + 1]
    lea   esi, [r12 - 1]
    lea   rdx, [rip + nums]
    mov   ecx, offset MAXNUM
    call  parse_numbers
    cmp   eax, -1
    je    .Lbuild_bad
    mov   r13d, eax                 # how many
    xor   ecx, ecx
.Lbuild_fill:
    cmp   ecx, r13d
    jae   .Lbuild_filled
    mov   eax, [rip + nums + rcx*4]
    mov   [rip + elems + rcx*8 + pq.prio], eax
    mov   [rip + elems + rcx*8 + pq.payload], ecx
    inc   ecx
    jmp   .Lbuild_fill
.Lbuild_filled:
    mov   r14, [rip + pq_cmps]
    test  ebx, ebx
    jnz   .Lbuild_by_pushes
    lea   rdi, [rip + q]
    lea   rsi, [rip + elems]
    mov   edx, r13d
    call  pq_load
    test  eax, eax
    jz    .Lbuild_oom
    say   m_heapify
    jmp   .Lbuild_report
.Lbuild_by_pushes:
    lea   rdi, [rip + q]
    call  pq_free                   # empty the queue, then push one by one
    xor   ebx, ebx
.Lbuild_push:
    cmp   ebx, r13d
    jae   .Lbuild_pushed
    lea   rdi, [rip + q]
    mov   esi, [rip + nums + rbx*4]
    mov   edx, ebx
    call  pq_push
    test  eax, eax
    jz    .Lbuild_oom
    inc   ebx
    jmp   .Lbuild_push
.Lbuild_pushed:
    say   m_pushes
.Lbuild_report:
    mov   edi, r13d
    call  write_num
    say   m_elements
    mov   rdi, [rip + pq_cmps]
    sub   rdi, r14
    call  write_num
    say   m_comparisons
    jmp   .Lbuild_out
.Lbuild_oom:
    say   m_oom
    jmp   .Lbuild_out
.Lbuild_bad:
    say   m_bad
.Lbuild_out:
    pop   r14
    pop   r13
    pop   rbx
    ret

# sort_copy(): heapsort a copy of the queue and print it
sort_copy:
    push  rbx
    push  r12
    push  r13
    mov   r12d, [rip + q + vec.len]
    test  r12d, r12d
    jz    .Lsort_copy_none
    lea   rdi, [r12*8]
    call  mem_alloc
    test  rax, rax
    jz    .Lsort_copy_oom
    mov   rbx, rax
    mov   rdi, rax
    mov   rsi, [rip + q + vec.data]
    lea   rcx, [r12*8]
    cld
    rep movsb                       # the copy
    mov   r13, [rip + pq_cmps]
    mov   rdi, rbx
    mov   esi, r12d
    call  pq_heapsort_desc
    say   m_sorted
    mov   rdi, rbx
    mov   esi, r12d
    call  print_array
    say   m_heapsort
    mov   rdi, rbx
    call  mem_free
    mov   edi, r12d
    call  write_num
    say   m_elements
    mov   rdi, [rip + pq_cmps]
    sub   rdi, r13
    call  write_num
    say   m_comparisons
    jmp   .Lsort_copy_out
.Lsort_copy_none:
    say   m_sorted
    say   m_nl
    jmp   .Lsort_copy_out
.Lsort_copy_oom:
    say   m_oom
.Lsort_copy_out:
    pop   r13
    pop   r12
    pop   rbx
    ret

_start:
    lea   rdi, [rip + q]
    call  pq_init
.L_start_read:
    lea   rdi, [rip + line]
    mov   esi, 1024
    call  read_line
    cmp   rax, -1
    je    .L_start_exit
    test  rax, rax
    jz    .L_start_unknown
    mov   r12, rax                  # the line length
    movzx ebx, byte ptr [rip + line]
    cmp   bl, 'e'
    je    .L_start_push
    cmp   bl, 'b'
    je    .L_start_heapify
    cmp   bl, 'B'
    je    .L_start_pushes
    cmp   r12, 1
    jne   .L_start_unknown          # the rest take no arguments
    cmp   bl, 'x'
    je    .L_start_pop
    cmp   bl, 'k'
    je    .L_start_peek
    cmp   bl, 's'
    je    .L_start_show
    cmp   bl, 'o'
    je    .L_start_sort
    cmp   bl, 'c'
    je    .L_start_cmps
    cmp   bl, 'l'
    je    .L_start_layout
.L_start_unknown:
    say   m_unknown
    jmp   .L_start_read
.L_start_push:
    lea   rdi, [rip + line + 1]
    lea   esi, [r12 - 1]
    lea   rdx, [rip + nums]
    mov   ecx, 2
    call  parse_numbers
    cmp   eax, 2
    jne   .L_start_bad
    lea   rdi, [rip + q]
    mov   esi, [rip + nums]
    mov   edx, [rip + nums + 4]
    call  pq_push
    test  eax, eax
    jz    .L_start_oom
    say   m_pushed
    mov   edi, [rip + nums]
    call  write_num
    say   m_colon
    mov   edi, [rip + nums + 4]
    call  write_num
    say   m_nl
    jmp   .L_start_read
.L_start_pop:
    lea   rdi, [rip + q]
    lea   rsi, [rip + pair]
    call  pq_pop
    test  eax, eax
    jz    .L_start_is_empty
    say   m_popped
    lea   rdi, [rip + pair]
    call  print_pair
    say   m_nl
    jmp   .L_start_read
.L_start_peek:
    lea   rdi, [rip + q]
    call  pq_peek
    test  rax, rax
    jz    .L_start_is_empty
    mov   rbx, rax
    say   m_smallest
    mov   rdi, rbx
    call  print_pair
    say   m_nl
    jmp   .L_start_read
.L_start_is_empty:
    say   m_empty
    jmp   .L_start_read
.L_start_show:
    call  show
    jmp   .L_start_read
.L_start_heapify:
    xor   esi, esi
    call  build
    jmp   .L_start_read
.L_start_pushes:
    mov   esi, 1
    call  build
    jmp   .L_start_read
.L_start_sort:
    call  sort_copy
    jmp   .L_start_read
.L_start_cmps:
    say   m_cmps
    mov   rdi, [rip + pq_cmps]
    call  write_num
    say   m_nl
    jmp   .L_start_read
.L_start_layout:
    say   m_layout
    jmp   .L_start_read
.L_start_bad:
    say   m_bad
    jmp   .L_start_read
.L_start_oom:
    say   m_oom
    jmp   .L_start_read
.L_start_exit:
    lea   rdi, [rip + q]
    call  pq_free
    mov   eax, 60
    xor   edi, edi
    syscall
