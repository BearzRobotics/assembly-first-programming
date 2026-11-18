# bst.asm - a BINARY SEARCH TREE you can poke at: lib/tree_functions.inc driven by one command per line.
#   i K   insert the key K (its payload is 2K)         f K   find K, and say how many comparisons the search made
#   d K   delete K                                      p     print the keys in order (an explicit stack, no recursion)
#   m     the smallest and the largest key              h     the height: the number of levels
#   s     draw the tree on its side (RECURSIVE)         v     dump the node table: indexes, links, the free list
#   r     walk the tree RECURSIVELY and report how much stack that needed
#   c     the comparisons counted so far                l     the layout of a node
# Build: make    Run: printf 'i 50\ni 30\ni 70\ns\np\n' | ./bst
.intel_syntax noprefix

.globl _start
.include "io.inc"
.include "tree.inc"

.equ REC_FRAME, 32                  # the bytes one call of `walk` uses: return address, two saved registers, one pad

.data
defstr m_inserted, "inserted "
defstr m_node, " (node "
defstr m_close, ")\n"
defstr m_found, "found "
defstr m_at_node, " at node "
defstr m_payload, " (payload "
defstr m_after, ") after "
defstr m_after2, " after "
defstr m_comparisons, " comparisons\n"
defstr m_not_found, " not found"
defstr m_deleted, "deleted "
defstr m_in_order, "in order:"
defstr m_none_text, " (empty)"
defstr m_min, "min "
defstr m_max, ", max "
defstr m_empty, "empty\n"
defstr m_height, "height "
defstr m_nodes, " nodes\n"
defstr m_comma_space, ", "
defstr m_cmps, "comparisons: "
defstr m_dump_root, "root "
defstr m_dump_free, " free "
defstr m_dump_count, " count "
defstr m_dump_slots, " slots "
defstr m_slot_key, ": key "
defstr m_slot_payload, " payload "
defstr m_slot_left, " left "
defstr m_slot_right, " right "
defstr m_dash, "-"
defstr m_rec, "recursive walk: "
defstr m_rec2, " nodes, deepest "
defstr m_rec3, " calls, "
defstr m_rec4, " bytes per call, "
defstr m_rec5, " bytes of stack\n"
defstr m_layout, "node: key at 0, payload at 4, left at 8, right at 12, 16 bytes; tree descriptor: "
defstr m_layout2, " bytes\n"
defstr m_bad, "bad arguments\n"
defstr m_unknown, "unknown command\n"
defstr m_oom, "out of memory\n"
defstr m_space, " "
defstr m_nl, "\n"
defstr m_indent, "    "
defstr m_empty_tree, "(empty)\n"

.bss
        .balign 8
t:          .skip tree_size
line:       .skip 256
rec_base:   .skip 8
rec_min:    .skip 8
rec_depth:  .skip 4
rec_count:  .skip 4

.text
# node_addr(esi = index) -> rax = address of that node
node_addr:
    mov   eax, esi
    shl   rax, 4
    add   rax, [rip + t + tree.nodes + vec.data]
    ret

# print_link(edi = a link): the index, or "-" for no link
print_link:
    sub   rsp, 8
    cmp   edi, TREE_NONE
    jne   .Lprint_link_num
    say   m_dash
    jmp   .Lprint_link_out
.Lprint_link_num:
    call  write_num
.Lprint_link_out:
    add   rsp, 8
    ret

# cb_print(edi = key, esi, rdx, ecx): the in-order callback of `p`: print " key"
cb_print:
    sub   rsp, 8
    mov   [rsp], edi
    say   m_space
    mov   edi, [rsp]
    call  write_num
    add   rsp, 8
    ret

# draw(edi = index, esi = depth): the subtree on its side: the right child above, the node, the left child below.
# RECURSIVE. (Compare tree_inorder, which does the same kind of walk with a stack of its own.)
draw:
    push  rbx
    push  r12
    push  r13
    cmp   edi, TREE_NONE
    je    .Ldraw_out
    mov   ebx, edi
    mov   r12d, esi
    mov   esi, ebx
    call  node_addr
    mov   edi, [rax + tnode.right]
    lea   esi, [r12 + 1]
    call  draw
    xor   r13d, r13d
.Ldraw_indent:
    cmp   r13d, r12d
    jae   .Ldraw_key
    say   m_indent
    inc   r13d
    jmp   .Ldraw_indent
.Ldraw_key:
    mov   esi, ebx
    call  node_addr
    mov   edi, [rax + tnode.key]
    call  write_num
    say   m_nl
    mov   esi, ebx
    call  node_addr
    mov   edi, [rax + tnode.left]
    lea   esi, [r12 + 1]
    call  draw
.Ldraw_out:
    pop   r13
    pop   r12
    pop   rbx
    ret

# walk(edi = index, esi = depth): visit the subtree in order, RECURSIVELY, counting nodes and measuring the stack.
# Every call uses exactly REC_FRAME bytes: the return address, rbx, r12, and 8 bytes of padding that keep rsp aligned.
walk:
    push  rbx
    push  r12
    sub   rsp, 8
    mov   ebx, edi
    mov   r12d, esi
    cmp   r12d, [rip + rec_depth]
    jbe   .Lwalk_nodeep
    mov   [rip + rec_depth], r12d   # the deepest call so far
.Lwalk_nodeep:
    cmp   rsp, [rip + rec_min]
    jae   .Lwalk_nomin
    mov   [rip + rec_min], rsp      # the lowest stack address so far
.Lwalk_nomin:
    mov   esi, ebx
    call  node_addr
    mov   edi, [rax + tnode.left]
    cmp   edi, TREE_NONE
    je    .Lwalk_visit
    lea   esi, [r12 + 1]
    call  walk
.Lwalk_visit:
    inc   dword ptr [rip + rec_count]
    mov   esi, ebx
    call  node_addr
    mov   edi, [rax + tnode.right]
    cmp   edi, TREE_NONE
    je    .Lwalk_out
    lea   esi, [r12 + 1]
    call  walk
.Lwalk_out:
    add   rsp, 8
    pop   r12
    pop   rbx
    ret

# recursive_walk(): run `walk` from the root and print what it cost
recursive_walk:
    sub   rsp, 8
    mov   dword ptr [rip + rec_depth], 0
    mov   dword ptr [rip + rec_count], 0
    mov   [rip + rec_base], rsp
    mov   rax, rsp
    mov   [rip + rec_min], rax
    mov   edi, [rip + t + tree.root]
    cmp   edi, TREE_NONE
    je    .Lrecursive_walk_report
    mov   esi, 1
    call  walk
.Lrecursive_walk_report:
    say   m_rec
    mov   edi, [rip + rec_count]
    call  write_num
    say   m_rec2
    mov   edi, [rip + rec_depth]
    call  write_num
    say   m_rec3
    mov   edi, offset REC_FRAME
    call  write_num
    say   m_rec4
    mov   rax, [rip + rec_base]
    sub   rax, [rip + rec_min]
    mov   edi, eax
    call  write_num
    say   m_rec5
    add   rsp, 8
    ret

# dump(): the node table
dump:
    push  rbx
    push  r12
    push  r13
    say   m_dump_root
    mov   edi, [rip + t + tree.root]
    call  print_link
    say   m_dump_free
    mov   edi, [rip + t + tree.free]
    call  print_link
    say   m_dump_count
    mov   edi, [rip + t + tree.count]
    call  write_num
    say   m_dump_slots
    mov   r12d, [rip + t + tree.nodes + vec.len]
    mov   edi, r12d
    call  write_num
    say   m_nl
    xor   ebx, ebx
.Ldump_row:
    cmp   ebx, r12d
    jae   .Ldump_out
    mov   esi, ebx
    call  node_addr
    mov   r13, rax
    say   m_space
    say   m_space
    mov   edi, ebx
    call  write_num
    say   m_slot_key
    mov   edi, [r13 + tnode.key]
    call  write_num
    say   m_slot_payload
    mov   edi, [r13 + tnode.payload]
    call  write_num
    say   m_slot_left
    mov   edi, [r13 + tnode.left]
    call  print_link
    say   m_slot_right
    mov   edi, [r13 + tnode.right]
    call  print_link
    say   m_nl
    inc   ebx
    jmp   .Ldump_row
.Ldump_out:
    pop   r13
    pop   r12
    pop   rbx
    ret

# arg(rax = line length) -> eax = the number after "X ", edx = 0 if there is one; edx = 1 if the line is not "X N"
arg:
    sub   rsp, 8
    cmp   rax, 3
    jb    .Larg_bad
    cmp   byte ptr [rip + line + 1], ' '
    jne   .Larg_bad
    lea   rdi, [rip + line + 2]
    lea   rsi, [rax - 2]
    call  parse_uint
    jmp   .Larg_out
.Larg_bad:
    mov   edx, 1
.Larg_out:
    add   rsp, 8
    ret

_start:
    lea   rdi, [rip + t]
    xor   esi, esi
    xor   edx, edx
    call  tree_init
.L_start_read:
    lea   rdi, [rip + line]
    mov   esi, 256
    call  read_line
    cmp   rax, -1
    je    .L_start_exit
    test  rax, rax
    jz    .L_start_unknown
    mov   r12, rax
    movzx ebx, byte ptr [rip + line]
    cmp   bl, 'i'
    je    .L_start_insert
    cmp   bl, 'f'
    je    .L_start_find
    cmp   bl, 'd'
    je    .L_start_delete
    cmp   r12, 1
    jne   .L_start_unknown
    cmp   bl, 'p'
    je    .L_start_print
    cmp   bl, 'm'
    je    .L_start_minmax
    cmp   bl, 'h'
    je    .L_start_height
    cmp   bl, 's'
    je    .L_start_draw
    cmp   bl, 'v'
    je    .L_start_dump
    cmp   bl, 'r'
    je    .L_start_rec
    cmp   bl, 'c'
    je    .L_start_cmps
    cmp   bl, 'l'
    je    .L_start_layout
.L_start_unknown:
    say   m_unknown
    jmp   .L_start_read
.L_start_insert:
    mov   rax, r12
    call  arg
    test  edx, edx
    jnz   .L_start_bad
    mov   r13d, eax                 # the key
    lea   rdi, [rip + t]
    mov   esi, r13d
    lea   edx, [r13 + r13]          # the payload: 2K (wraps around at 32 bits)
    call  tree_insert
    cmp   eax, -1
    je    .L_start_oom
    mov   r14d, eax
    say   m_inserted
    mov   edi, r13d
    call  write_num
    say   m_node
    mov   edi, r14d
    call  write_num
    say   m_close
    jmp   .L_start_read
.L_start_find:
    mov   rax, r12
    call  arg
    test  edx, edx
    jnz   .L_start_bad
    mov   r13d, eax
    lea   rdi, [rip + t]
    mov   esi, r13d
    call  tree_find
    mov   r15d, edx                 # comparisons
    cmp   eax, -1
    je    .L_start_find_none
    mov   r14d, eax
    say   m_found
    mov   edi, r13d
    call  write_num
    say   m_at_node
    mov   edi, r14d
    call  write_num
    say   m_payload
    mov   esi, r14d
    call  node_addr
    mov   edi, [rax + tnode.payload]
    call  write_num
    say   m_after
    mov   edi, r15d
    call  write_num
    say   m_comparisons
    jmp   .L_start_read
.L_start_find_none:
    mov   edi, r13d
    call  write_num
    say   m_not_found
    say   m_after2
    mov   edi, r15d
    call  write_num
    say   m_comparisons
    jmp   .L_start_read
.L_start_delete:
    mov   rax, r12
    call  arg
    test  edx, edx
    jnz   .L_start_bad
    mov   r13d, eax
    lea   rdi, [rip + t]
    mov   esi, r13d
    call  tree_remove
    test  eax, eax
    jz    .L_start_delete_none
    say   m_deleted
    mov   edi, r13d
    call  write_num
    say   m_nl
    jmp   .L_start_read
.L_start_delete_none:
    mov   edi, r13d
    call  write_num
    say   m_not_found
    say   m_nl
    jmp   .L_start_read
.L_start_print:
    say   m_in_order
    cmp   dword ptr [rip + t + tree.count], 0
    jne   .L_start_print_some
    say   m_none_text
.L_start_print_some:
    lea   rdi, [rip + t]
    lea   rsi, [rip + cb_print]
    xor   edx, edx
    call  tree_inorder
    test  eax, eax
    jz    .L_start_oom
    say   m_nl
    jmp   .L_start_read
.L_start_minmax:
    lea   rdi, [rip + t]
    call  tree_min
    cmp   eax, -1
    je    .L_start_is_empty
    mov   esi, eax
    call  node_addr
    mov   r13d, [rax + tnode.key]
    lea   rdi, [rip + t]
    call  tree_max
    mov   esi, eax
    call  node_addr
    mov   r14d, [rax + tnode.key]
    say   m_min
    mov   edi, r13d
    call  write_num
    say   m_max
    mov   edi, r14d
    call  write_num
    say   m_nl
    jmp   .L_start_read
.L_start_is_empty:
    say   m_empty
    jmp   .L_start_read
.L_start_height:
    lea   rdi, [rip + t]
    call  tree_height
    cmp   eax, -1
    je    .L_start_oom
    mov   r13d, eax
    say   m_height
    mov   edi, r13d
    call  write_num
    say   m_comma_space
    mov   edi, [rip + t + tree.count]
    call  write_num
    say   m_nodes
    jmp   .L_start_read
.L_start_draw:
    mov   edi, [rip + t + tree.root]
    cmp   edi, TREE_NONE
    jne   .L_start_draw_some
    say   m_empty_tree
    jmp   .L_start_read
.L_start_draw_some:
    xor   esi, esi
    call  draw
    jmp   .L_start_read
.L_start_dump:
    call  dump
    jmp   .L_start_read
.L_start_rec:
    call  recursive_walk
    jmp   .L_start_read
.L_start_cmps:
    say   m_cmps
    mov   rdi, [rip + tree_cmps]
    call  write_num
    say   m_nl
    jmp   .L_start_read
.L_start_layout:
    say   m_layout
    mov   edi, offset tree_size
    call  write_num
    say   m_layout2
    jmp   .L_start_read
.L_start_bad:
    say   m_bad
    jmp   .L_start_read
.L_start_oom:
    say   m_oom
    jmp   .L_start_read
.L_start_exit:
    lea   rdi, [rip + t]
    call  tree_free
    mov   eax, 60
    xor   edi, edi
    syscall
