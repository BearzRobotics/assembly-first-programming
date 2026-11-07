; lists.asm - a singly LINKED LIST of numbers, with nodes taken from a free-list pool.
;
; A node is 16 bytes:   [ next: 8 bytes, the address of the next node (0 = the end) ][ value: 4 bytes ][ 4 unused ]
; The list is just `head`, the address of the first node (0 = empty list). To reach the n-th node you must follow
; n links: there is no arithmetic that jumps to it. In exchange, nothing ever has to move: putting a node at the
; front is two stores, and removing one is a single link rewritten.
;
; Nodes come from a POOL: we ask the allocator for a big block, cut it into 16-byte nodes, and chain the unused
; ones into a FREE LIST (itself a linked list: each free node's `next` points to the next free node). node_new
; takes the first free node; node_free puts one back. No system call per node.
;
; Commands, one per line:   f N (push N at the front)   b N (append N at the back)   r N (remove the first N)
;                           v (reverse the list in place)   p (print)
; Build: make    Run: printf 'f 1\nf 2\nb 3\np\n' | ./lists
default rel
global _start
%include "io.inc"
%include "vec.inc"

struc node
    .next:  resq 1
    .value: resd 1
            alignb 8
endstruc                            ; node_size = 16

CHUNK_BYTES equ 4080                ; what one page of the allocator holds: 255 nodes

section .data
defstr m_ok,      "ok", 10
defstr m_walked,  "ok (walked "
defstr m_close,   " nodes)", 10
defstr m_removed, "removed (checked "
defstr m_missing, "not found (checked "
defstr m_rclose,  " nodes)", 10
defstr m_rev,     "reversed", 10
defstr m_list,    "list:"
defstr m_none,    " (empty)"
defstr m_space,   " "
defstr m_nl,      10
defstr m_bad,     "unknown command", 10
defstr m_oom,     "out of memory", 10

section .bss
head:       resq 1                  ; first node of the list, or 0
free_head:  resq 1                  ; first node of the free list, or 0
chunks:     resb vec_size           ; the addresses of the pool's big blocks (a vec of qwords), to free at the end
line:       resb 64

section .text
; node_new() -> rax = a node (value and next are garbage: the caller sets them), or 0 if out of memory
node_new:
    push  rbx
    mov   rax, [free_head]
    test  rax, rax
    jnz   .have
    ; the free list is empty: get another big block and chain its nodes into the free list
    mov   edi, CHUNK_BYTES
    call  mem_alloc
    test  rax, rax
    jz    .out
    mov   rbx, rax
    push  rax                       ; vec_push copies an element from memory: make one on the stack
    mov   rdi, chunks
    mov   rsi, rsp
    call  vec_push                  ; remember the block, so that it can be freed at the end
    pop   rcx
    test  rax, rax
    jz    .out
    xor   ecx, ecx                  ; carve: node k lives at rbx + 16k and points to node k+1
.carve:
    lea   rax, [rbx + rcx*8]        ; rcx counts in units of 2 here
    lea   rdx, [rbx + rcx*8 + 16]
    mov   [rax + node.next], rdx
    add   rcx, 2
    cmp   rcx, CHUNK_BYTES / 8
    jb    .carve
    ; the last node's next must be the old free list (0, since we only get here when it is empty)
    mov   qword [rbx + CHUNK_BYTES - 16 + node.next], 0
    mov   [free_head], rbx
    mov   rax, rbx
.have:
    mov   rdx, [rax + node.next]    ; take the first free node off the free list
    mov   [free_head], rdx
.out:
    pop   rbx
    ret

; node_free(rdi = node): put it back on the free list
node_free:
    mov   rax, [free_head]
    mov   [rdi + node.next], rax
    mov   [free_head], rdi
    ret

; push_front(edi = value) -> eax = 1, or 0 if out of memory
push_front:
    push  rbx
    mov   ebx, edi
    call  node_new
    test  rax, rax
    jz    .fail
    mov   [rax + node.value], ebx
    mov   rdx, [head]
    mov   [rax + node.next], rdx    ; the new node points at the old first node ...
    mov   [head], rax               ; ... and becomes the first one
    mov   eax, 1
    pop   rbx
    ret
.fail:
    xor   eax, eax
    pop   rbx
    ret

; push_back(edi = value) -> eax = 1 (or 0 if out of memory), edx = how many nodes were walked to find the end
push_back:
    push  rbx
    push  r12
    mov   ebx, edi
    call  node_new
    test  rax, rax
    jz    .fail
    mov   [rax + node.value], ebx
    mov   qword [rax + node.next], 0
    xor   r12d, r12d                ; nodes walked
    mov   rdx, [head]
    test  rdx, rdx
    jnz   .walk
    mov   [head], rax               ; the list was empty: the new node is the whole list
    jmp   .done
.walk:
    inc   r12d
    mov   rcx, [rdx + node.next]
    test  rcx, rcx
    jz    .link
    mov   rdx, rcx
    jmp   .walk
.link:
    mov   [rdx + node.next], rax    ; the old last node now points at the new one
.done:
    mov   eax, 1
    mov   edx, r12d
    pop   r12
    pop   rbx
    ret
.fail:
    xor   eax, eax
    xor   edx, edx
    pop   r12
    pop   rbx
    ret

; remove_value(edi = value) -> eax = 1 if removed, 0 if absent; edx = nodes checked
; Walks with TWO pointers: `prev` (the node before the current one, 0 at the front) and the current node,
; so that the link into the doomed node can be rewritten to skip it.
remove_value:
    xor   r8d, r8d                  ; prev
    mov   rcx, [head]               ; current
    xor   edx, edx                  ; checked
.next:
    test  rcx, rcx
    jz    .absent
    inc   edx
    cmp   [rcx + node.value], edi
    je    .found
    mov   r8, rcx
    mov   rcx, [rcx + node.next]
    jmp   .next
.found:
    mov   rax, [rcx + node.next]
    test  r8, r8
    jnz   .middle
    mov   [head], rax               ; removing the first node: head moves on
    jmp   .unlinked
.middle:
    mov   [r8 + node.next], rax     ; the previous node skips over the removed one
.unlinked:
    mov   r9d, edx
    mov   rdi, rcx
    call  node_free
    mov   edx, r9d
    mov   eax, 1
    ret
.absent:
    xor   eax, eax
    ret

; reverse(): turn every link around, in place
reverse:
    xor   eax, eax                  ; prev = 0
    mov   rcx, [head]
.step:
    test  rcx, rcx
    jz    .done
    mov   rdx, [rcx + node.next]    ; remember where to go next
    mov   [rcx + node.next], rax    ; point this node backward
    mov   rax, rcx                  ; prev = this node
    mov   rcx, rdx
    jmp   .step
.done:
    mov   [head], rax               ; the old last node is the new first
    ret

print_list:
    push  rbx
    say   m_list
    mov   rbx, [head]
    test  rbx, rbx
    jnz   .item
    say   m_none
    jmp   .end
.item:
    say   m_space
    mov   edi, [rbx + node.value]
    call  write_num
    mov   rbx, [rbx + node.next]
    test  rbx, rbx
    jnz   .item
.end:
    say   m_nl
    pop   rbx
    ret

; free_pool(): give every big block back
free_pool:
    push  rbx
    xor   ebx, ebx
.next:
    mov   rdi, chunks
    mov   esi, ebx
    call  vec_get
    test  rax, rax
    jz    .done
    mov   rdi, [rax]
    call  mem_free
    inc   ebx
    jmp   .next
.done:
    mov   rdi, chunks
    call  vec_free
    pop   rbx
    ret

_start:
    mov   rdi, chunks
    mov   esi, 8
    call  vec_init
.read:
    mov   rdi, line
    mov   esi, 64
    call  read_line
    cmp   rax, -1
    je    .exit
    test  rax, rax
    jz    .unknown
    movzx ebx, byte [line]
    cmp   bl, 'p'
    je    .do_print
    cmp   bl, 'v'
    je    .do_reverse
    cmp   bl, 'f'
    je    .number
    cmp   bl, 'b'
    je    .number
    cmp   bl, 'r'
    jne   .unknown
.number:
    cmp   rax, 3
    jb    .unknown
    lea   rdi, [line + 2]
    lea   rsi, [rax - 2]
    call  parse_uint
    test  edx, edx
    jnz   .unknown
    mov   r12d, eax                 ; the value
    cmp   bl, 'f'
    je    .do_front
    cmp   bl, 'b'
    je    .do_back
    mov   edi, r12d                 ; 'r'
    call  remove_value
    mov   r13d, edx
    test  eax, eax
    jz    .not_found
    say   m_removed
    jmp   .rcount
.not_found:
    say   m_missing
.rcount:
    mov   edi, r13d
    call  write_num
    say   m_rclose
    jmp   .read
.do_front:
    mov   edi, r12d
    call  push_front
    test  eax, eax
    jz    .oom
    say   m_ok
    jmp   .read
.do_back:
    mov   edi, r12d
    call  push_back
    test  eax, eax
    jz    .oom
    mov   r13d, edx
    say   m_walked
    mov   edi, r13d
    call  write_num
    say   m_close
    jmp   .read
.do_reverse:
    call  reverse
    say   m_rev
    jmp   .read
.do_print:
    call  print_list
    jmp   .read
.unknown:
    say   m_bad
    jmp   .read
.oom:
    say   m_oom
.exit:
    call  free_pool
    mov   eax, 60
    xor   edi, edi
    syscall
