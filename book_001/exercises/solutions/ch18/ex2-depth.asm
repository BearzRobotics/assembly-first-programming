# ex2-depth.asm - Chapter 18, guided exercise 2: the LEVEL of a key in a binary search tree.
# Level 1 is the root; a key one step below it is at level 2. The function follows the links itself (it does not call
# tree_find): at each node it compares, goes left or right, and counts the levels it has visited.
# Commands, one per line:   i K  insert K      w K  where is K: "K is at level L", or "K is not in the tree"
# Build: llvm-mc -filetype=obj -triple=x86_64-linux-gnu -g -I ../../../projects/ose-character-manager/lib ex2-depth.asm -o ex2.o && ld -o ex2 ex2.o
.intel_syntax noprefix

.globl _start
.include "io.inc"
.include "tree.inc"

.data
defstr m_at, " is at level "
defstr m_not, " is not in the tree\n"
defstr m_bad, "bad arguments\n"
defstr m_unknown, "unknown command\n"
defstr m_nl, "\n"

.bss
t:    .skip tree_size
line: .skip 64

.text
# level_of(rdi = tree*, esi = key) -> eax = the level (1 = root), or 0 if the key is not in the tree
level_of:
    mov   edx, [rdi + tree.root]    # edx = the node we are at
    mov   r8, [rdi + tree.nodes + vec.data]
    xor   eax, eax                  # the levels visited so far
.Llevel_of_next:
    cmp   edx, TREE_NONE
    je    .Llevel_of_none
    inc   eax
    mov   ecx, edx
    shl   rcx, 4
    add   rcx, r8                   # rcx = address of the node
    cmp   esi, [rcx + tnode.key]
    je    .Llevel_of_out
    jb    .Llevel_of_left
    mov   edx, [rcx + tnode.right]
    jmp   .Llevel_of_next
.Llevel_of_left:
    mov   edx, [rcx + tnode.left]
    jmp   .Llevel_of_next
.Llevel_of_none:
    xor   eax, eax
.Llevel_of_out:
    ret

_start:
    lea   rdi, [rip + t]
    xor   esi, esi
    xor   edx, edx
    call  tree_init
.L_start_read:
    lea   rdi, [rip + line]
    mov   esi, 64
    call  read_line
    cmp   rax, -1
    je    .L_start_exit
    cmp   rax, 3
    jb    .L_start_unknown
    movzx ebx, byte ptr [rip + line]
    cmp   byte ptr [rip + line + 1], ' '
    jne   .L_start_unknown
    lea   rdi, [rip + line + 2]
    lea   rsi, [rax - 2]
    call  parse_uint
    test  edx, edx
    jnz   .L_start_bad
    mov   r12d, eax                 # the key
    cmp   bl, 'i'
    je    .L_start_insert
    cmp   bl, 'w'
    je    .L_start_where
.L_start_unknown:
    say   m_unknown
    jmp   .L_start_read
.L_start_bad:
    say   m_bad
    jmp   .L_start_read
.L_start_insert:
    lea   rdi, [rip + t]
    mov   esi, r12d
    xor   edx, edx
    call  tree_insert
    jmp   .L_start_read
.L_start_where:
    lea   rdi, [rip + t]
    mov   esi, r12d
    call  level_of
    test  eax, eax
    jz    .L_start_absent
    mov   r13d, eax
    mov   edi, r12d
    call  write_num
    say   m_at
    mov   edi, r13d
    call  write_num
    say   m_nl
    jmp   .L_start_read
.L_start_absent:
    mov   edi, r12d
    call  write_num
    say   m_not
    jmp   .L_start_read
.L_start_exit:
    mov   eax, 60
    xor   edi, edi
    syscall
