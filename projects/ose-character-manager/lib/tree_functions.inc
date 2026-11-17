# tree_functions.inc - a BINARY SEARCH TREE with indexed nodes (Chapter 18).
#
# A tree is a descriptor (tree_size bytes) that owns a vec (Chapter 15) of NODES. A node is 16 bytes, four 32-bit fields:
#
#     tnode.key      offset 0    what the tree is ordered by (a number, or whatever the comparator makes of it)
#     tnode.payload  offset 4    what the caller wants back with the key (an index, an id)
#     tnode.left     offset 8    the INDEX of the left child in the vec, or TREE_NONE
#     tnode.right    offset 12   the INDEX of the right child in the vec, or TREE_NONE
#
# Links are indices, not pointers (Chapter 16). Four nodes fit in one 64-byte cache line, the vec can move when it grows without
# breaking a single link, and "no child" is the number 0xFFFFFFFF, not a null pointer.
#
# THE ORDER RULE. For every node, every key in its left subtree is LESS than its key, and every key in its right subtree is
# GREATER OR EQUAL. (Equal keys go right, so a duplicate comes out after the earlier one: the walk is stable.) Searching
# is then a walk from the root: smaller, go left; larger, go right; equal, found.
#
# THE COMPARATOR. Keys are 32-bit numbers, but "bigger" is decided by a function the tree is given at tree_init:
#     cmp(edi = key a, esi = key b, rdx = ctx) -> eax negative if a < b, zero if equal, positive if a > b
# With 0 for the function, keys are compared as unsigned numbers. A caller whose keys are, say, indexes of names can pass a
# comparator that looks the names up through ctx: the tree never needs to know what a key means.
#
# DELETED NODES are not shrunk out of the vec (that would renumber every link). They go on a FREE LIST, chained through the
# `left` field, and the next insert reuses the most recently freed slot.
#
# tree_cmps counts every call of the comparator, so the chapter can show the cost of a search.
#
# THE RULES:
#   * Every function takes the tree in rdi. A node index is valid until that node is removed; the node's ADDRESS is valid
#     only until the next insert (the vec may move): keep indices, never addresses.
#   * tree_insert can run out of memory: it returns -1 and changes nothing. tree_inorder and tree_height need a small
#     stack of their own and return 0 / -1 if they cannot get one.
#   * The comparator must not change the tree, and a callback given to tree_inorder must not insert or remove.
# System V AMD64 convention; results in rax / eax.

.intel_syntax noprefix

.equ TREE_NONE, 0xFFFFFFFF
.equ tnode.key, 0
.equ tnode.payload, 4
.equ tnode.left, 8
.equ tnode.right, 12
.equ tnode_size, 16

.equ tree.nodes, 0                              # a vec of nodes
.equ tree.root, tree.nodes + vec_size           # index of the root, or TREE_NONE
.equ tree.free, tree.root + 4                   # head of the free list, or TREE_NONE
.equ tree.count, tree.free + 4                  # how many nodes are in the tree (not counting free slots)
.equ tree.cmp, (tree.count + 4 + 7) & ~7        # address of the comparator
.equ tree.ctx, tree.cmp + 8                     # passed to the comparator in rdx
.equ tree_size, tree.ctx + 8

.bss
        .balign 8
tree_cmps: .skip 8                              # calls of the comparator since the program started

.text

# tree_cmp_u32(edi = a, esi = b, rdx = ctx) -> eax = -1, 0, or 1: the default comparator, unsigned numbers
tree_cmp_u32:
    xor   eax, eax
    cmp   edi, esi
    je    .Ltree_cmp_u32_out
    mov   eax, 1
    ja    .Ltree_cmp_u32_out
    mov   eax, -1
.Ltree_cmp_u32_out:
    ret

# tree_init(rdi = tree*, rsi = comparator or 0, rdx = ctx for the comparator)
tree_init:
    sub   rsp, 8
    mov   r8, rsi
    test  r8, r8
    jnz   .Ltree_init_have
    lea   r8, [rip + tree_cmp_u32]
.Ltree_init_have:
    mov   [rdi + tree.cmp], r8
    mov   [rdi + tree.ctx], rdx
    mov   dword ptr [rdi + tree.root], TREE_NONE
    mov   dword ptr [rdi + tree.free], TREE_NONE
    mov   dword ptr [rdi + tree.count], 0
    mov   esi, offset tnode_size
    call  vec_init                  # (rdi is still the tree: the vec is its first field)
    add   rsp, 8
    ret

# tree_free(rdi = tree*): give the nodes back; the tree is empty and may be reused (the comparator is kept)
tree_free:
    push  rbx
    mov   rbx, rdi
    call  vec_free
    mov   dword ptr [rbx + tree.root], TREE_NONE
    mov   dword ptr [rbx + tree.free], TREE_NONE
    mov   dword ptr [rbx + tree.count], 0
    pop   rbx
    ret

# tree_compare(rdi = tree*, esi = key a, edx = key b) -> eax: count the comparison, then call the tree's comparator
tree_compare:
    sub   rsp, 8
    inc   qword ptr [rip + tree_cmps]
    mov   r8, [rdi + tree.cmp]
    mov   r9, [rdi + tree.ctx]
    mov   edi, esi
    mov   esi, edx
    mov   rdx, r9
    call  r8
    add   rsp, 8
    ret

# tree_insert(rdi = tree*, esi = key, edx = payload) -> eax = index of the new node, or -1 if memory ran out
tree_insert:
    push  rbx
    push  r12
    push  r13
    push  r14
    push  r15
    sub   rsp, 16                   # [rsp] = the new node, built here before it is copied into the vec
    mov   rbx, rdi
    mov   r12d, esi
    mov   r13d, edx
    mov   eax, [rbx + tree.free]
    cmp   eax, TREE_NONE
    je    .Ltree_insert_grow
    mov   r14d, eax                 # reuse the most recently freed slot
    shl   rax, 4
    add   rax, [rbx + tree.nodes + vec.data]
    mov   ecx, [rax + tnode.left]   # the free list continues through `left`
    mov   [rbx + tree.free], ecx
    mov   [rax + tnode.key], r12d
    mov   [rax + tnode.payload], r13d
    mov   dword ptr [rax + tnode.left], TREE_NONE
    mov   dword ptr [rax + tnode.right], TREE_NONE
    jmp   .Ltree_insert_have_node
.Ltree_insert_grow:
    mov   [rsp + tnode.key], r12d
    mov   [rsp + tnode.payload], r13d
    mov   dword ptr [rsp + tnode.left], TREE_NONE
    mov   dword ptr [rsp + tnode.right], TREE_NONE
    lea   rdi, [rbx + tree.nodes]
    mov   rsi, rsp
    call  vec_push
    test  rax, rax
    jz    .Ltree_insert_fail
    mov   r14d, [rbx + tree.nodes + vec.len]
    dec   r14d                      # the new node's index: the last one
.Ltree_insert_have_node:
    inc   dword ptr [rbx + tree.count]
    mov   r15d, [rbx + tree.root]
    cmp   r15d, TREE_NONE
    jne   .Ltree_insert_walk
    mov   [rbx + tree.root], r14d   # the first node is the root
    jmp   .Ltree_insert_done
.Ltree_insert_walk:                 # r15d = the node we are looking at
    mov   rax, [rbx + tree.nodes + vec.data]
    mov   edx, r15d
    shl   rdx, 4
    mov   edx, [rax + rdx + tnode.key]
    mov   rdi, rbx
    mov   esi, r12d
    call  tree_compare              # new key against this node's key
    mov   rcx, [rbx + tree.nodes + vec.data]
    mov   edx, r15d
    shl   rdx, 4
    add   rcx, rdx                  # rcx = address of this node
    test  eax, eax
    js    .Ltree_insert_left        # new key < this key
    mov   eax, [rcx + tnode.right]  # new key >= this key: go right
    cmp   eax, TREE_NONE
    jne   .Ltree_insert_step
    mov   [rcx + tnode.right], r14d # an empty place: hang the new node here
    jmp   .Ltree_insert_done
.Ltree_insert_left:
    mov   eax, [rcx + tnode.left]
    cmp   eax, TREE_NONE
    jne   .Ltree_insert_step
    mov   [rcx + tnode.left], r14d
    jmp   .Ltree_insert_done
.Ltree_insert_step:
    mov   r15d, eax
    jmp   .Ltree_insert_walk
.Ltree_insert_done:
    mov   eax, r14d
    jmp   .Ltree_insert_out
.Ltree_insert_fail:
    mov   eax, -1
.Ltree_insert_out:
    add   rsp, 16
    pop   r15
    pop   r14
    pop   r13
    pop   r12
    pop   rbx
    ret

# tree_find(rdi = tree*, esi = key) -> eax = index of a node with that key (the first one on the way down), or -1
#                                      edx = how many comparisons this search made
tree_find:
    push  rbx
    push  r12
    push  r13
    push  r14
    sub   rsp, 8
    mov   rbx, rdi
    mov   r12d, esi
    mov   r13, [rip + tree_cmps]
    mov   r14d, [rbx + tree.root]
.Ltree_find_loop:
    cmp   r14d, TREE_NONE
    je    .Ltree_find_none
    mov   rax, [rbx + tree.nodes + vec.data]
    mov   edx, r14d
    shl   rdx, 4
    mov   edx, [rax + rdx + tnode.key]
    mov   rdi, rbx
    mov   esi, r12d
    call  tree_compare
    mov   rcx, [rbx + tree.nodes + vec.data]
    mov   edx, r14d
    shl   rdx, 4
    add   rcx, rdx                  # rcx = address of this node
    test  eax, eax
    jz    .Ltree_find_found
    js    .Ltree_find_left          # key < this key
    mov   r14d, [rcx + tnode.right]
    jmp   .Ltree_find_loop
.Ltree_find_left:
    mov   r14d, [rcx + tnode.left]
    jmp   .Ltree_find_loop
.Ltree_find_found:
    mov   eax, r14d
    jmp   .Ltree_find_out
.Ltree_find_none:
    mov   eax, -1
.Ltree_find_out:
    mov   rdx, [rip + tree_cmps]
    sub   rdx, r13                  # comparisons made by this call
    add   rsp, 8
    pop   r14
    pop   r13
    pop   r12
    pop   rbx
    ret

# tree_min(rdi = tree*) -> eax = index of the smallest key (follow `left` as far as it goes), or -1 if the tree is empty
tree_min:
    mov   eax, [rdi + tree.root]
    cmp   eax, TREE_NONE
    je    .Ltree_min_none
    mov   rcx, [rdi + tree.nodes + vec.data]
.Ltree_min_loop:
    mov   edx, eax
    shl   rdx, 4
    mov   edx, [rcx + rdx + tnode.left]
    cmp   edx, TREE_NONE
    je    .Ltree_min_out
    mov   eax, edx
    jmp   .Ltree_min_loop
.Ltree_min_none:
    mov   eax, -1
.Ltree_min_out:
    ret

# tree_max(rdi = tree*) -> eax = index of the largest key (follow `right`), or -1 if the tree is empty
tree_max:
    mov   eax, [rdi + tree.root]
    cmp   eax, TREE_NONE
    je    .Ltree_max_none
    mov   rcx, [rdi + tree.nodes + vec.data]
.Ltree_max_loop:
    mov   edx, eax
    shl   rdx, 4
    mov   edx, [rcx + rdx + tnode.right]
    cmp   edx, TREE_NONE
    je    .Ltree_max_out
    mov   eax, edx
    jmp   .Ltree_max_loop
.Ltree_max_none:
    mov   eax, -1
.Ltree_max_out:
    ret

# tree_remove(rdi = tree*, esi = key) -> eax = 1 if a node with that key was removed, 0 if there is none
# Three cases, once the node is found:
#   no children     its parent's link becomes "none"
#   one child       its parent's link points at that child instead (the node is cut out of the chain)
#   two children    the node keeps its place; it takes the key and payload of its SUCCESSOR (the smallest key in its
#                   right subtree, which has no left child), and the successor's node is cut out instead
tree_remove:
    push  rbx
    push  r12
    push  r13
    push  r14
    push  r15
    mov   rbx, rdi
    mov   r12d, esi
    mov   r13d, TREE_NONE           # parent of the node being examined
    mov   r14d, [rbx + tree.root]   # the node being examined
    xor   r15d, r15d                # 1 if r14 is its parent's LEFT child
.Ltree_remove_search:
    cmp   r14d, TREE_NONE
    je    .Ltree_remove_none
    mov   rax, [rbx + tree.nodes + vec.data]
    mov   edx, r14d
    shl   rdx, 4
    mov   edx, [rax + rdx + tnode.key]
    mov   rdi, rbx
    mov   esi, r12d
    call  tree_compare
    test  eax, eax
    jz    .Ltree_remove_found
    mov   r13d, r14d                # go one level down: the examined node becomes the parent
    mov   rcx, [rbx + tree.nodes + vec.data]
    mov   edx, r14d
    shl   rdx, 4
    add   rcx, rdx
    cmp   eax, 0
    jl    .Ltree_remove_go_left
    xor   r15d, r15d
    mov   r14d, [rcx + tnode.right]
    jmp   .Ltree_remove_search
.Ltree_remove_go_left:
    mov   r15d, 1
    mov   r14d, [rcx + tnode.left]
    jmp   .Ltree_remove_search
.Ltree_remove_found:
    mov   rsi, [rbx + tree.nodes + vec.data]
    mov   eax, r14d
    shl   rax, 4
    add   rax, rsi                  # rax = address of the node to remove
    mov   ecx, [rax + tnode.left]
    mov   edx, [rax + tnode.right]
    cmp   ecx, TREE_NONE
    je    .Ltree_remove_at_most_one
    cmp   edx, TREE_NONE
    je    .Ltree_remove_at_most_one
# two children: find the successor, the leftmost node of the right subtree
    mov   r8d, r14d                 # r8 = parent of the successor
    mov   r9d, edx                  # r9 = the successor
.Ltree_remove_leftmost:
    mov   r10d, r9d
    shl   r10, 4
    add   r10, rsi                  # r10 = address of the successor
    mov   r11d, [r10 + tnode.left]
    cmp   r11d, TREE_NONE
    je    .Ltree_remove_have_successor
    mov   r8d, r9d
    mov   r9d, r11d
    jmp   .Ltree_remove_leftmost
.Ltree_remove_have_successor:
    mov   ecx, [r10 + tnode.key]
    mov   [rax + tnode.key], ecx    # the successor's key and payload move up into the node
    mov   ecx, [r10 + tnode.payload]
    mov   [rax + tnode.payload], ecx
    mov   ecx, [r10 + tnode.right]  # the successor's node is cut out: its right child takes its place
    cmp   r8d, r14d
    jne   .Ltree_remove_succ_is_left
    mov   [rax + tnode.right], ecx  # the successor was the node's own right child
    jmp   .Ltree_remove_release_succ
.Ltree_remove_succ_is_left:
    mov   edx, r8d
    shl   rdx, 4
    add   rdx, rsi
    mov   [rdx + tnode.left], ecx
.Ltree_remove_release_succ:
    mov   r14d, r9d                 # the slot to put on the free list
    jmp   .Ltree_remove_release
.Ltree_remove_at_most_one:
    cmp   ecx, TREE_NONE
    cmovne edx, ecx                 # edx = the child that remains (the left one if there is one), or none
    cmp   r13d, TREE_NONE
    jne   .Ltree_remove_has_parent
    mov   [rbx + tree.root], edx    # the node was the root
    jmp   .Ltree_remove_release
.Ltree_remove_has_parent:
    mov   ecx, r13d
    shl   rcx, 4
    add   rcx, rsi
    test  r15d, r15d
    jz    .Ltree_remove_parent_right
    mov   [rcx + tnode.left], edx
    jmp   .Ltree_remove_release
.Ltree_remove_parent_right:
    mov   [rcx + tnode.right], edx
.Ltree_remove_release:              # put slot r14 on the free list
    mov   rax, [rbx + tree.nodes + vec.data]
    mov   ecx, r14d
    shl   rcx, 4
    add   rcx, rax
    mov   eax, [rbx + tree.free]
    mov   [rcx + tnode.left], eax
    mov   [rbx + tree.free], r14d
    dec   dword ptr [rbx + tree.count]
    mov   eax, 1
    jmp   .Ltree_remove_out
.Ltree_remove_none:
    xor   eax, eax
.Ltree_remove_out:
    pop   r15
    pop   r14
    pop   r13
    pop   r12
    pop   rbx
    ret

# tree_height(rdi = tree*) -> eax = the number of levels (0 for an empty tree, 1 for a single node), or -1 if memory ran out
# Walks the whole tree with an EXPLICIT stack of (depth, index) pairs kept in a vec: no recursion.
tree_height:
    push  rbx
    push  r12
    push  r13
    push  r14
    sub   rsp, 40                   # [rsp] = the stack's vec descriptor, [rsp + 24] = one pair
    mov   rbx, rdi
    mov   rdi, rsp
    mov   esi, 8
    call  vec_init
    xor   r12d, r12d                # the greatest depth seen
    mov   eax, [rbx + tree.root]
    cmp   eax, TREE_NONE
    je    .Ltree_height_done
    mov   rdx, 1
    shl   rdx, 32
    or    rax, rdx                  # (depth 1) << 32 | root
    mov   [rsp + 24], rax
    mov   rdi, rsp
    lea   rsi, [rsp + 24]
    call  vec_push
    test  rax, rax
    jz    .Ltree_height_fail
.Ltree_height_next:
    mov   rdi, rsp
    lea   rsi, [rsp + 24]
    call  vec_pop
    test  eax, eax
    jz    .Ltree_height_done
    mov   rax, [rsp + 24]
    mov   r13, rax
    shr   r13, 32                   # r13 = depth
    mov   r14d, eax                 # r14 = node index
    cmp   r13d, r12d
    jbe   .Ltree_height_nomax
    mov   r12d, r13d
.Ltree_height_nomax:
    mov   rcx, [rbx + tree.nodes + vec.data]
    mov   eax, r14d
    shl   rax, 4
    add   rcx, rax
    mov   eax, [rcx + tnode.left]
    cmp   eax, TREE_NONE
    je    .Ltree_height_right
    lea   rdx, [r13 + 1]
    shl   rdx, 32
    or    rax, rdx
    mov   [rsp + 24], rax
    mov   rdi, rsp
    lea   rsi, [rsp + 24]
    call  vec_push
    test  rax, rax
    jz    .Ltree_height_fail
    mov   rcx, [rbx + tree.nodes + vec.data]    # (the tree's vec did not move, but be consistent)
    mov   eax, r14d
    shl   rax, 4
    add   rcx, rax
.Ltree_height_right:
    mov   eax, [rcx + tnode.right]
    cmp   eax, TREE_NONE
    je    .Ltree_height_next
    lea   rdx, [r13 + 1]
    shl   rdx, 32
    or    rax, rdx
    mov   [rsp + 24], rax
    mov   rdi, rsp
    lea   rsi, [rsp + 24]
    call  vec_push
    test  rax, rax
    jnz   .Ltree_height_next
.Ltree_height_fail:
    mov   r12d, -1
.Ltree_height_done:
    mov   rdi, rsp
    call  vec_free
    mov   eax, r12d
    add   rsp, 40
    pop   r14
    pop   r13
    pop   r12
    pop   rbx
    ret

# tree_inorder(rdi = tree*, rsi = callback, rdx = ctx) -> eax = 1, or 0 if memory ran out for the stack
# Visits every node in KEY ORDER (smallest first) with an EXPLICIT stack of indices, no recursion:
#   go left as far as possible, pushing each node on the way; pop one, visit it, then do the same from its right child.
# The callback is  cb(edi = key, esi = payload, rdx = ctx, ecx = node index)  and must not change the tree.
tree_inorder:
    push  rbx
    push  r12
    push  r13
    push  r14
    push  r15
    sub   rsp, 32                   # [rsp] = the stack's vec descriptor, [rsp + 24] = one index
    mov   rbx, rdi
    mov   r12, rsi
    mov   r13, rdx
    mov   rdi, rsp
    mov   esi, 4
    call  vec_init
    mov   r14d, [rbx + tree.root]   # the node we are about to descend from
.Ltree_inorder_descend:
    cmp   r14d, TREE_NONE
    je    .Ltree_inorder_pop
    mov   [rsp + 24], r14d
    mov   rdi, rsp
    lea   rsi, [rsp + 24]
    call  vec_push                  # remember this node: its turn comes after its whole left subtree
    test  rax, rax
    jz    .Ltree_inorder_fail
    mov   rax, [rbx + tree.nodes + vec.data]
    mov   edx, r14d
    shl   rdx, 4
    mov   r14d, [rax + rdx + tnode.left]
    jmp   .Ltree_inorder_descend
.Ltree_inorder_pop:
    mov   rdi, rsp
    lea   rsi, [rsp + 24]
    call  vec_pop
    test  eax, eax
    jz    .Ltree_inorder_ok         # the stack is empty: finished
    mov   r15d, [rsp + 24]          # the node to visit
    mov   rax, [rbx + tree.nodes + vec.data]
    mov   ecx, r15d
    shl   rcx, 4
    add   rax, rcx
    mov   edi, [rax + tnode.key]
    mov   esi, [rax + tnode.payload]
    mov   rdx, r13
    mov   ecx, r15d
    call  r12
    mov   rax, [rbx + tree.nodes + vec.data]
    mov   edx, r15d
    shl   rdx, 4
    mov   r14d, [rax + rdx + tnode.right]
    jmp   .Ltree_inorder_descend
.Ltree_inorder_ok:
    mov   r15d, 1
    jmp   .Ltree_inorder_out
.Ltree_inorder_fail:
    xor   r15d, r15d
.Ltree_inorder_out:
    mov   rdi, rsp
    call  vec_free
    mov   eax, r15d
    add   rsp, 32
    pop   r15
    pop   r14
    pop   r13
    pop   r12
    pop   rbx
    ret
