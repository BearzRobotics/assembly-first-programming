# Exercise 4: lists.asm with a new command  c  that prints how many nodes the list has. It WALKS the list (cost O(n)
# every time). The alternative, a counter updated by every push and remove, makes  c  O(1) and costs one extra store
# on each f, b, and r. Original header follows.
# lists.asm - a singly LINKED LIST of numbers, with nodes taken from a free-list pool.
#
# A node is 16 bytes:   [ next: 8 bytes, the address of the next node (0 = the end) ][ value: 4 bytes ][ 4 unused ]
# The list is just `head`, the address of the first node (0 = empty list). To reach the n-th node you must follow
# n links: there is no arithmetic that jumps to it. In exchange, nothing ever has to move: putting a node at the
# front is two stores, and removing one is a single link rewritten.
#
# Nodes come from a POOL: we ask the allocator for a big block, cut it into 16-byte nodes, and chain the unused
# ones into a FREE LIST (itself a linked list: each free node's `next` points to the next free node). node_new
# takes the first free node; node_free puts one back. No system call per node.
#
# Commands, one per line:   f N (push N at the front)   b N (append N at the back)   r N (remove the first N)
#                           v (reverse the list in place)   p (print)
# Build: make    Run: printf 'f 1\nf 2\nb 3\np\n' | ./lists
.intel_syntax noprefix

.globl _start
.include "io.inc"
.include "vec.inc"

# layout of node: each field is a constant holding its byte offset
.equ node.next, 0
.equ node.value, node.next + 8
.equ node_size, ((node.value + 4) + 7) & ~7 # node_size = 16 (rounded up to a multiple of 8)

.equ CHUNK_BYTES, 4080              # what one page of the allocator holds: 255 nodes

.data
defstr m_count, "count: "
defstr m_ok, "ok\n"
defstr m_walked, "ok (walked "
defstr m_close, " nodes)\n"
defstr m_removed, "removed (checked "
defstr m_missing, "not found (checked "
defstr m_rclose, " nodes)\n"
defstr m_rev, "reversed\n"
defstr m_list, "list:"
defstr m_none, " (empty)"
defstr m_space, " "
defstr m_nl, "\n"
defstr m_bad, "unknown command\n"
defstr m_oom, "out of memory\n"

.bss
head:   .skip 8                     # first node of the list, or 0
free_head: .skip 8                  # first node of the free list, or 0
chunks: .skip vec_size              # the addresses of the pool's big blocks (a vec of qwords), to free at the end
line:   .skip 64

.text
# node_new() -> rax = a node (value and next are garbage: the caller sets them), or 0 if out of memory
node_new:
    push  rbx
    mov   rax, [rip + free_head]
    test  rax, rax
    jnz   .Lnode_new_have
# the free list is empty: get another big block and chain its nodes into the free list
    mov   edi, offset CHUNK_BYTES
    call  mem_alloc
    test  rax, rax
    jz    .Lnode_new_out
    mov   rbx, rax
    push  rax                       # vec_push copies an element from memory: make one on the stack
    mov   rdi, offset chunks
    mov   rsi, rsp
    call  vec_push                  # remember the block, so that it can be freed at the end
    pop   rcx
    test  rax, rax
    jz    .Lnode_new_out
    xor   ecx, ecx                  # carve: node k lives at rbx + 16k and points to node k+1
.Lnode_new_carve:
    lea   rax, [rbx + rcx*8]        # rcx counts in units of 2 here
    lea   rdx, [rbx + rcx*8 + 16]
    mov   [rax + node.next], rdx
    add   rcx, 2
    cmp   rcx, CHUNK_BYTES / 8
    jb    .Lnode_new_carve
# the last node's next must be the old free list (0, since we only get here when it is empty)
    mov   qword ptr [rbx + CHUNK_BYTES - 16 + node.next], 0
    mov   [rip + free_head], rbx
    mov   rax, rbx
.Lnode_new_have:
    mov   rdx, [rax + node.next]    # take the first free node off the free list
    mov   [rip + free_head], rdx
.Lnode_new_out:
    pop   rbx
    ret

# node_free(rdi = node): put it back on the free list
node_free:
    mov   rax, [rip + free_head]
    mov   [rdi + node.next], rax
    mov   [rip + free_head], rdi
    ret

# push_front(edi = value) -> eax = 1, or 0 if out of memory
push_front:
    push  rbx
    mov   ebx, edi
    call  node_new
    test  rax, rax
    jz    .Lpush_front_fail
    mov   [rax + node.value], ebx
    mov   rdx, [rip + head]
    mov   [rax + node.next], rdx    # the new node points at the old first node ...
    mov   [rip + head], rax         # ... and becomes the first one
    mov   eax, 1
    pop   rbx
    ret
.Lpush_front_fail:
    xor   eax, eax
    pop   rbx
    ret

# push_back(edi = value) -> eax = 1 (or 0 if out of memory), edx = how many nodes were walked to find the end
push_back:
    push  rbx
    push  r12
    mov   ebx, edi
    call  node_new
    test  rax, rax
    jz    .Lpush_back_fail
    mov   [rax + node.value], ebx
    mov   qword ptr [rax + node.next], 0
    xor   r12d, r12d                # nodes walked
    mov   rdx, [rip + head]
    test  rdx, rdx
    jnz   .Lpush_back_walk
    mov   [rip + head], rax         # the list was empty: the new node is the whole list
    jmp   .Lpush_back_done
.Lpush_back_walk:
    inc   r12d
    mov   rcx, [rdx + node.next]
    test  rcx, rcx
    jz    .Lpush_back_link
    mov   rdx, rcx
    jmp   .Lpush_back_walk
.Lpush_back_link:
    mov   [rdx + node.next], rax    # the old last node now points at the new one
.Lpush_back_done:
    mov   eax, 1
    mov   edx, r12d
    pop   r12
    pop   rbx
    ret
.Lpush_back_fail:
    xor   eax, eax
    xor   edx, edx
    pop   r12
    pop   rbx
    ret

# remove_value(edi = value) -> eax = 1 if removed, 0 if absent; edx = nodes checked
# Walks with TWO pointers: `prev` (the node before the current one, 0 at the front) and the current node,
# so that the link into the doomed node can be rewritten to skip it.
remove_value:
    xor   r8d, r8d                  # prev
    mov   rcx, [rip + head]         # current
    xor   edx, edx                  # checked
.Lremove_value_next:
    test  rcx, rcx
    jz    .Lremove_value_absent
    inc   edx
    cmp   [rcx + node.value], edi
    je    .Lremove_value_found
    mov   r8, rcx
    mov   rcx, [rcx + node.next]
    jmp   .Lremove_value_next
.Lremove_value_found:
    mov   rax, [rcx + node.next]
    test  r8, r8
    jnz   .Lremove_value_middle
    mov   [rip + head], rax         # removing the first node: head moves on
    jmp   .Lremove_value_unlinked
.Lremove_value_middle:
    mov   [r8 + node.next], rax     # the previous node skips over the removed one
.Lremove_value_unlinked:
    mov   r9d, edx
    mov   rdi, rcx
    call  node_free
    mov   edx, r9d
    mov   eax, 1
    ret
.Lremove_value_absent:
    xor   eax, eax
    ret

# reverse(): turn every link around, in place
reverse:
    xor   eax, eax                  # prev = 0
    mov   rcx, [rip + head]
.Lreverse_step:
    test  rcx, rcx
    jz    .Lreverse_done
    mov   rdx, [rcx + node.next]    # remember where to go next
    mov   [rcx + node.next], rax    # point this node backward
    mov   rax, rcx                  # prev = this node
    mov   rcx, rdx
    jmp   .Lreverse_step
.Lreverse_done:
    mov   [rip + head], rax         # the old last node is the new first
    ret

# count_nodes() -> eax = the number of nodes in the list (walks the whole list)
count_nodes:
    xor   eax, eax
    mov   rcx, [rip + head]
.Lcount_nodes_next:
    test  rcx, rcx
    jz    .Lcount_nodes_done
    inc   eax
    mov   rcx, [rcx + node.next]
    jmp   .Lcount_nodes_next
.Lcount_nodes_done:
    ret

print_list:
    push  rbx
    say   m_list
    mov   rbx, [rip + head]
    test  rbx, rbx
    jnz   .Lprint_list_item
    say   m_none
    jmp   .Lprint_list_end
.Lprint_list_item:
    say   m_space
    mov   edi, [rbx + node.value]
    call  write_num
    mov   rbx, [rbx + node.next]
    test  rbx, rbx
    jnz   .Lprint_list_item
.Lprint_list_end:
    say   m_nl
    pop   rbx
    ret

# free_pool(): give every big block back
free_pool:
    push  rbx
    xor   ebx, ebx
.Lfree_pool_next:
    mov   rdi, offset chunks
    mov   esi, ebx
    call  vec_get
    test  rax, rax
    jz    .Lfree_pool_done
    mov   rdi, [rax]
    call  mem_free
    inc   ebx
    jmp   .Lfree_pool_next
.Lfree_pool_done:
    mov   rdi, offset chunks
    call  vec_free
    pop   rbx
    ret

_start:
    mov   rdi, offset chunks
    mov   esi, 8
    call  vec_init
.L_start_read:
    mov   rdi, offset line
    mov   esi, 64
    call  read_line
    cmp   rax, -1
    je    .L_start_exit
    test  rax, rax
    jz    .L_start_unknown
    movzx ebx, byte ptr [rip + line]
    cmp   bl, 'p'
    je    .L_start_do_print
    cmp   bl, 'v'
    je    .L_start_do_reverse
    cmp   bl, 'c'
    je    .L_start_do_count
    cmp   bl, 'f'
    je    .L_start_number
    cmp   bl, 'b'
    je    .L_start_number
    cmp   bl, 'r'
    jne   .L_start_unknown
.L_start_number:
    cmp   rax, 3
    jb    .L_start_unknown
    lea   rdi, [rip + line + 2]
    lea   rsi, [rax - 2]
    call  parse_uint
    test  edx, edx
    jnz   .L_start_unknown
    mov   r12d, eax                 # the value
    cmp   bl, 'f'
    je    .L_start_do_front
    cmp   bl, 'b'
    je    .L_start_do_back
    mov   edi, r12d                 # 'r'
    call  remove_value
    mov   r13d, edx
    test  eax, eax
    jz    .L_start_not_found
    say   m_removed
    jmp   .L_start_rcount
.L_start_not_found:
    say   m_missing
.L_start_rcount:
    mov   edi, r13d
    call  write_num
    say   m_rclose
    jmp   .L_start_read
.L_start_do_count:
    call  count_nodes
    mov   r12d, eax
    say   m_count
    mov   edi, r12d
    call  write_num
    say   m_nl
    jmp   .L_start_read
.L_start_do_front:
    mov   edi, r12d
    call  push_front
    test  eax, eax
    jz    .L_start_oom
    say   m_ok
    jmp   .L_start_read
.L_start_do_back:
    mov   edi, r12d
    call  push_back
    test  eax, eax
    jz    .L_start_oom
    mov   r13d, edx
    say   m_walked
    mov   edi, r13d
    call  write_num
    say   m_close
    jmp   .L_start_read
.L_start_do_reverse:
    call  reverse
    say   m_rev
    jmp   .L_start_read
.L_start_do_print:
    call  print_list
    jmp   .L_start_read
.L_start_unknown:
    say   m_bad
    jmp   .L_start_read
.L_start_oom:
    say   m_oom
.L_start_exit:
    call  free_pool
    mov   eax, 60
    xor   edi, edi
    syscall
