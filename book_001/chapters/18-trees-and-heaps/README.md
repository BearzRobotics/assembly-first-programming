# Chapter 18 — Trees and Heaps

**Prerequisites:** Chapters 12 (records), 13 (counting the cost of an algorithm), 14 (dynamic memory), 15 (the `vec`), and 16 (an index, not a pointer).

<!-- diagrams: 16 -->

**By the end of this chapter you can:**
- Explain what a **binary search tree** is, state its **order rule**, and say why the *shape* of the tree, not the number of nodes, decides what a search costs.
- Build a tree whose nodes live in an array and whose links are **indices**, and say what that buys over pointers.
- **Insert**, **search**, and **delete** (all three cases), and walk the tree **in order** both recursively and with an **explicit stack**, and put a number on what the recursion costs.
- Show with measurements that the same keys in a different order give a tree of height 10 or height 1,023.
- Name what **balancing** does and what other languages ship instead of a plain binary tree.
- Build a **binary heap** in an array, with the index arithmetic for parents and children, and write **sift-up**, **sift-down**, **heapify**, and **heapsort**.
- Use a heap as a **priority queue**, and explain why its elements are compared as one 64-bit number.
- Give the OSE party **initiative order** (a priority queue) and **alphabetical order** (a search tree).

## 18.1 Nodes that point to nodes

Chapter 13 found a name in a sorted array with **binary search**: look in the middle, throw away half, repeat. For a million items that is twenty comparisons, and it was a triumph. It had one cost we did not talk about: the array must *stay* sorted. To insert a new item you slide everything after it up by one place (the `vec_insert` of Chapter 15), which is O(*n*). A program that inserts as often as it searches pays for it every time.

A **binary search tree** keeps the items in order *without* sliding anything. Each item, called a **node**, says where two others are: one that comes before it and one that comes after. Searching starts at one node, the **root**, and at each step goes to the "before" side or the "after" side, discarding half of what is left, just as binary search does. Insertion finds the empty place where the item belongs and **hangs it there**. Nothing moves.

```text
 an array, kept sorted:                          a tree of the same seven keys:
 +----+----+----+----+----+----+----+
 | 20 | 30 | 40 | 50 | 60 | 70 | 80 |                          50              <- the root
 +----+----+----+----+----+----+----+                       /      \
   insert 55: slide 60, 70, 80 up                         30          70
   (three moves)                                         /  \        /  \
                                                       20    40    60    80
                                                       insert 55: compare with 50, 70, 60, then hang it
                                                       to the left of 60. (nothing moves)
```

The cost is not free. The tree needs two links per item (more memory), and, as §18.7 will show, an unlucky order of insertions turns it into a list. This chapter builds the tree, measures the unlucky case honestly, and then builds the other tree that matters in practice: the **heap**, which gives up ordering the whole collection in exchange for always knowing where the smallest item is.

Everything here is in this directory (`make` builds the programs, `make test` runs the tests, including a check that the numbers in this text are the numbers the programs print). Two programs let you poke at the structures: `bst` (a binary search tree) and `heap` (a priority queue), each driven by one command per line. They are built on two new library files, [`tree.inc`](../../projects/ose-character-manager/lib/tree.inc) and [`pq.inc`](../../projects/ose-character-manager/lib/pq.inc), that sit on the `vec` of Chapter 15.

## 18.2 A tree in an array: indices, not pointers

The classic tree is built from nodes that hold the *addresses* of their children, each node allocated separately (Chapter 14). Chapter 16 gave us a reason to do it differently. A node here is **16 bytes in a row of an array**, and a link is the **index** of another row:

```text
 tnode (16 bytes)                                 the tree's nodes: a vec of tnodes
 offset  size  field                                 index    key   payload   left   right
 +----+----+----+----+----+----+----+----+         +-------+------+--------+------+-------+
 |  0 |  4 | key       what the tree is ordered by  |   0   |  50  |  100   |  1   |   2   |
 +----+----+----+----+                              |   1   |  30  |   60   |  3   |   4   |
 |  4 |  4 | payload   what the caller wants back   |   2   |  70  |  140   |  5   |   6   |
 +----+----+----+----+                              |   3   |  20  |   40   |  -   |   -   |
 |  8 |  4 | left      index of the left child      |  ...                                  |
 +----+----+----+----+                              +-------+------+--------+------+-------+
 | 12 |  4 | right     index of the right child     "-" is the number 0xFFFFFFFF (TREE_NONE)
 +----+----+----+----+
```

Three things follow, all consequences of Chapter 16:

- **The nodes sit next to each other.** Four fit in one 64-byte cache line, and a tree that is built mostly in order is read mostly in order.
- **The vec can move.** When `vec_push` grows the array (§15.4) every node moves, and no link breaks, because an index means "row *i* of whatever the array is now". A pointer-based tree would have to be rebuilt.
- **"No child" is a number**, `0xFFFFFFFF`, not a null pointer. It is the one index a tree will never have (a vec of four billion nodes would be 64 GiB).

The `bst` program can print its own layout, and the descriptor that owns the nodes (the `vec`, the root index, the head of the free list of §18.6, a node count, and the comparison function of §18.3):

<!-- run: printf 'l\n' | ./bst -->
```text
$ printf 'l\n' | ./bst
node: key at 0, payload at 4, left at 8, right at 12, 16 bytes; tree descriptor: 56 bytes
```
<!-- expect: printf 'l\n' | ./bst => node: key at 0, payload at 4, left at 8, right at 12, 16 bytes; tree descriptor: 56 bytes -->

## 18.3 The order rule and searching

A tree is a binary search tree if it obeys one rule at **every** node:

> every key in the **left** subtree is *less than* this node's key, and every key in the **right** subtree is *greater than or equal to* it.

(Equal keys go right, so a second 60 ends up after the first and the in-order walk of §18.5 returns equal keys in the order they came in.) A search is then a walk from the root: smaller than this node, go left; larger, go right; equal, found; no child there, not in the tree. Every step is one comparison, and the **number of comparisons is the number of levels visited**:

<!-- run: printf 'i 50\ni 30\ni 70\ni 20\ni 40\ni 60\ni 80\nf 60\nf 65\n' | ./bst | tail -2 -->
```text
$ printf 'i 50\ni 30\ni 70\ni 20\ni 40\ni 60\ni 80\nf 60\nf 65\n' | ./bst | tail -2
found 60 at node 5 (payload 120) after 3 comparisons
65 not found after 3 comparisons
```
<!-- expect: printf 'i 50\ni 30\ni 70\ni 20\ni 40\ni 60\ni 80\nf 60\n' | ./bst | tail -1 => found 60 at node 5 (payload 120) after 3 comparisons -->

Finding 60 took 3 comparisons (50, then 70, then 60), and so did finding that 65 is *not* there (50, 70, 60, and then 60's right side is empty). `tree_find` also returns the number of comparisons, which comes from a counter the tree keeps (`tree_cmps`, as `party_find_name` of Chapter 16 counted the characters it examined). Counting is how Chapter 13 compared algorithms, and it is how this chapter compares shapes.

**The comparison is a function you give the tree.** Keys are 32-bit numbers, but "bigger" is decided by a *comparator*, passed to `tree_init`:

```text
cmp(edi = key a, esi = key b, rdx = ctx) -> eax negative if a < b, zero if equal, positive if a > b
```

With `0` the keys are compared as unsigned numbers. The OSE milestone (§18.14) passes a comparator whose keys are *indexes of characters* and which looks up their names: the tree orders names without ever holding one. This is the same idea as C's `qsort` and `bsearch`, which also take a function pointer, and as the closures that Rust's and Zig's sorted containers take. In assembly it is one `call` through a register.

## 18.4 Insertion

To insert a key: if the tree is empty, the new node is the root. Otherwise walk down exactly as a search would; at the first empty link, store the new node's index there. In the library the new node is first appended to the vec (or taken from the free list, §18.6), so its index is known, and only then is it linked in:

<!-- listing: ../../projects/ose-character-manager/lib/tree_functions.inc:154-179 -->
```asm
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
```

Read it as a loop: compare the new key with the key of node `r15d`; `js` (the comparison said "less") goes left, otherwise right; if that link is empty, store `r14d`, the new node's index; otherwise `r15d` becomes that link and the loop repeats. The node's *address* is recomputed from the vec's `data` field every time round, because it is an address, and Chapter 15 said to keep indices and to take an address only for as long as you need it.

Here are seven insertions, in the order 50, 30, 70, 20, 40, 60, 80, drawn by [`draw.py`](draw.py) (the pictures in this chapter are made by a program and checked, not drawn by hand), and then the same tree as `bst` prints it on its side with the `s` command (the right subtree above, the root at the left edge):

<!-- run: python3 draw.py bst 50 30 70 20 40 60 80 -->
```text
                    50
               /            \
        30                      70
      /      \                /      \
  20          40          60          80
```

<!-- run: printf 'i 50\ni 30\ni 70\ni 20\ni 40\ni 60\ni 80\ns\n' | ./bst | tail -7 -->
```text
$ printf 'i 50\ni 30\ni 70\ni 20\ni 40\ni 60\ni 80\ns\n' | ./bst | tail -7
        80
    70
        60
50
        40
    30
        20
```

## 18.5 Walking the tree in order

Visiting every key in order, smallest first, is the tree's other great trick: *left subtree, then this node, then right subtree*. Written recursively it is three lines in any language, and `bst`'s `s` command is exactly that (it draws as it walks):

<!-- listing: bst.asm:104-139 -->
```asm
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
```

**The recursion has a price, and it is paid on the stack.** Each call to `walk` (the recursive walk behind the `r` command) uses exactly 32 bytes: the return address, two saved registers, and 8 bytes of padding to keep `rsp` aligned (Chapter 9). A tree of *n* levels needs *n* nested calls. The program measures its own stack:

<!-- run: printf 'i 50\ni 30\ni 70\ni 20\ni 40\ni 60\ni 80\nr\n' | ./bst | tail -1 -->
```text
$ printf 'i 50\ni 30\ni 70\ni 20\ni 40\ni 60\ni 80\nr\n' | ./bst | tail -1
recursive walk: 7 nodes, deepest 3 calls, 32 bytes per call, 96 bytes of stack
```
<!-- run: python3 gen_keys.py sorted 3000 > /tmp/sorted3000.in; echo r >> /tmp/sorted3000.in; ./bst < /tmp/sorted3000.in | tail -1 -->
```text
$ (python3 gen_keys.py sorted 3000; echo r) | ./bst | tail -1
recursive walk: 3000 nodes, deepest 3000 calls, 32 bytes per call, 96000 bytes of stack
```
<!-- expect: python3 gen_keys.py sorted 3000 > /tmp/sorted3000.in; echo r >> /tmp/sorted3000.in; ./bst < /tmp/sorted3000.in | tail -1 => 96000 bytes of stack -->

Seven nodes in a full tree: 3 levels, 96 bytes. 3,000 keys inserted in sorted order (a chain, §18.7): 3,000 levels, 96,000 bytes. That is more than the whole memory of some small microcontrollers (Chapter 29 meets one), and Linux typically gives a process a stack of 8 MiB (`ulimit -s` says so), so the program is fine. Ask for a stack of 64 KiB, as a small embedded system or a thread might have, and it is not:

<!-- run: sh -c 'ulimit -s 64; env -i ./bst < /tmp/sorted3000.in > /dev/null 2>&1; echo exit status $?' -->
```text
$ sh -c 'ulimit -s 64; env -i ./bst < sorted3000.in > /dev/null 2>&1; echo exit status $?'
exit status 139
```

(`env -i` starts the program with an empty environment, so that the shell's own variables do not use part of the 64 KiB before the program begins.) Exit status 139 is 128 + 11: the process was killed by signal 11, `SIGSEGV`, because a `call` tried to push below the end of its stack (Chapter 2 met the same signal). The data was fine; the *method* ran out of room. A walk that cannot afford the recursion uses an **explicit stack**, a vec of node indices on the heap, which a program can make as large as memory. The `p` command does that, through `tree_inorder`: *go left as far as possible, pushing every node on the way; pop one, visit it, and start again from its right child.* [`draw.py walk`](draw.py) shows every step for a five-key tree:

<!-- run: python3 draw.py walk 50 30 70 20 40 -->
```text
step  action                 stack (top on the right)   visited so far
   1  push 50, go left       50
   2  push 30, go left       50 30
   3  push 20, go left       50 30 20
   4  pop 20, visit it       50 30                      20
   5  pop 30, visit it       50                         20 30
   6  push 40, go left       50 40                      20 30
   7  pop 40, visit it       50                         20 30 40
   8  pop 50, visit it                                  20 30 40 50
   9  push 70, go left       70                         20 30 40 50
  10  pop 70, visit it                                  20 30 40 50 70
  11  stack empty: done
```

And here is the same loop in the library. The heart of it is two nested loops: go left and push, pop and visit.

<!-- listing: ../../projects/ose-character-manager/lib/tree_functions.inc:509-522 -->
```asm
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
```

The result is the same keys in the same order, with four bytes of stack-like memory per level on the heap instead of 32 on the hardware stack:

<!-- run: python3 gen_keys.py sorted 3000 > /tmp/sorted3000p.in; echo p >> /tmp/sorted3000p.in; sh -c 'ulimit -s 64; env -i ./bst < /tmp/sorted3000p.in' | tail -1 | wc -w -->
```text
$ sh -c 'ulimit -s 64; env -i ./bst < sorted3000p.in' | tail -1 | wc -w
3002
```

(3,002 words: the label `in order:` is two of them and the other 3,000 are the keys, from the same program with the same 64 KiB limit that killed the recursive walk.) The general lesson is Chapter 9's, seen from the other side: **recursion borrows the machine's stack, and a data structure can outgrow it.** Any recursive algorithm can be written with an explicit stack; what changes is that you now see, and size, the memory you were using anyway.

## 18.6 Deleting a node

Deletion has three cases, by how many children the doomed node has.

1. **No children.** Cut the link from its parent.
2. **One child.** Link its parent straight to that child. The node drops out of the chain.
3. **Two children.** The node cannot simply go, because two subtrees hang from it and its parent has room for one link. Instead the node **stays**, and takes the key and payload of its **successor**: the smallest key of its right subtree, which is the next key in order. That successor has no left child (otherwise it would not be the smallest), so it falls under case 1 or 2 and is cut out instead. The order rule still holds, because the successor was greater than everything on the left and no greater than anything else on the right.

[`draw.py bst-delete`](draw.py) shows one of each. Case 1 deletes a leaf, 20:

<!-- run: python3 draw.py bst-delete "50 30 70 20 40 60 80" 20 -->
```text
before:
                    50
               /            \
        30                      70
      /      \                /      \
  20          40          60          80

after deleting 20:
              50
         /            \
  30                      70
       \                /      \
        40          60          80
```

Case 2 deletes 30 from a tree where it has only one child, 40, because 20 was inserted last and is not there:

<!-- run: python3 draw.py bst-delete "50 30 70 40 60 80" 30 -->
```text
before:
              50
         /            \
  30                      70
       \                /      \
        40          60          80

after deleting 30:
        50
      /         \
  40                70
                  /      \
              60          80
```

Case 3 deletes the root of the full tree, 50, which has two children. Its successor is 60 (go right to 70, then left as far as possible), so 60 moves up and 60's old place is cut out:

<!-- run: python3 draw.py bst-delete "50 30 70 20 40 60 80" 50 -->
```text
before:
                    50
               /            \
        30                      70
      /      \                /      \
  20          40          60          80

after deleting 50:
                    60
               /         \
        30                70
      /      \                 \
  20          40                80
```

**Deleted nodes are not removed from the array.** Shifting the vec would renumber every link. Instead a deleted node's slot goes on a **free list**, chained through its own `left` field, and the next insert reuses the most recently freed slot. The `v` command dumps the whole node table, free slots included. Delete 20, 30 and 50 from the full tree and look:

<!-- run: printf 'i 50\ni 30\ni 70\ni 20\ni 40\ni 60\ni 80\nd 20\nd 30\nd 50\nv\n' | ./bst | tail -8 -->
```text
$ printf 'i 50\ni 30\ni 70\ni 20\ni 40\ni 60\ni 80\nd 20\nd 30\nd 50\nv\n' | ./bst | tail -8
root 0 free 5 count 4 slots 7
  0: key 60 payload 120 left 4 right 2
  1: key 30 payload 60 left 3 right 4
  2: key 70 payload 140 left - right 6
  3: key 20 payload 40 left - right -
  4: key 40 payload 80 left - right -
  5: key 60 payload 120 left 1 right -
  6: key 80 payload 160 left - right -
```

Slot 5 (the old successor) is at the head of the free list, `free 5`, and its `left` field, 1, points at slot 1 (the node deleted before it), which points at slot 3. Slots 1, 3 and 5 still hold their old keys, but they are not in the tree: only nodes reachable from the root are. Now insert 55 and see which slot it takes:

<!-- run: printf 'i 50\ni 30\ni 70\ni 20\ni 40\ni 60\ni 80\nd 20\nd 30\nd 50\ni 55\nv\n' | ./bst | sed -n '11,12p;17,18p' -->
```text
$ printf 'i 50\ni 30\ni 70\ni 20\ni 40\ni 60\ni 80\nd 20\nd 30\nd 50\ni 55\nv\n' | ./bst | sed -n '11,12p;17,18p'
inserted 55 (node 5)
root 0 free 1 count 5 slots 7
  4: key 40 payload 80 left - right 5
  5: key 55 payload 110 left - right -
```

55 went into slot 5, and the free list moved on to slot 1. This is the free list of Chapter 15's linked-list pool, now chained through a field the live node does not need. (Chapter 19 turns the idea into a reusable allocator.) The code for the three cases is `tree_remove` in [`tree_functions.inc`](../../projects/ose-character-manager/lib/tree_functions.inc); the exercise in §18.15 has you predict these tables by hand.

## 18.7 The shape decides the cost

Chapter 13 counted comparisons for linear and binary search, and this is where a tree can disappoint. The cost of a search is the **height** of the tree: how many levels it has. The same keys can make very different trees, depending on the order they arrive in. Take the seven keys 1 to 7. In *sorted* order every key is larger than all before it, so each goes to the right of the last. In an order that starts from the middle, they fill the levels:

<!-- run: python3 draw.py bst 1 2 3 4 5 6 7 -->
```text
   1
       \
         2
             \
               3
                   \
                     4
                         \
                           5
                               \
                                 6
                                     \
                                       7
```

<!-- run: python3 draw.py bst 4 2 6 1 3 5 7 -->
```text
                     4
               /            \
         2                       6
      /      \                /      \
   1           3           5           7
```

The first is a **linked list that happens to be built from tree nodes**. Searching for 7 takes 7 comparisons, which is what a linear search would have cost. The second has height 3. Now measure it with 1,023 keys (one less than 2<sup>10</sup>, so that a perfect tree has exactly ten full levels). [`gen_keys.py`](gen_keys.py) writes the insert commands in four orders, and `bst` reports the height and the total number of comparisons the 1,023 insertions made:

<!-- run: python3 gen_keys.py sorted 1023 | ./bst | tail -2 -->
```text
$ python3 gen_keys.py sorted 1023 | ./bst | tail -2
height 1023, 1023 nodes
comparisons: 522753
```
<!-- run: python3 gen_keys.py shuffled 1023 1 | ./bst | tail -2 -->
```text
$ python3 gen_keys.py shuffled 1023 1 | ./bst | tail -2
height 24, 1023 nodes
comparisons: 12206
```
<!-- run: python3 gen_keys.py balanced 1023 | ./bst | tail -2 -->
```text
$ python3 gen_keys.py balanced 1023 | ./bst | tail -2
height 10, 1023 nodes
comparisons: 8194
```
<!-- expect: python3 gen_keys.py reverse 1023 | ./bst | tail -2 => height 1023, 1023 nodes -->

| Insertion order (1,023 keys) | Height | Comparisons for all the insertions |
|---|---|---|
| sorted: 1, 2, 3, ... | 1,023 | 522,753 |
| reverse: 1023, 1022, ... | 1,023 | 522,753 |
| shuffled (seed 1) | 24 | 12,206 |
| balanced: the middle first | 10 | 8,194 |

Sorted order costs 522,753 = 1,023 × 1,022 ÷ 2 comparisons: the *n*(*n*−1)/2 of Chapter 13's quadratic algorithms, from a structure we adopted to avoid them. A random order does not give a perfect tree, but it gives a good one: the 24 levels are more than twice the ideal ten, and the 12,206 comparisons are about 12 per key. (Seeds 2, 3 and 4 gave heights of 21, 23 and 21; the proof that random insertion gives an expected height near 2 log<sub>2</sub> *n* is in any algorithms book.) The only thing standing between a plain binary search tree and a linked list is **the order of the input**, which the program does not control. And a very common input is already sorted: timestamps, ids, a file read in order.

**Balancing** is the answer, and this chapter does not implement it, only says what it is. A **self-balancing** tree notices when one side gets too tall and **rotates** nodes to repair it, at a cost of a few link changes per insertion, so that the height stays at most about 2 log<sub>2</sub> *n* whatever the input order. An AVL tree is the simplest: every node's two subtrees may differ in height by at most one, and a *rotation* restores that:

```text
 insert 30, 20, 10 in a plain tree:         the AVL tree sees node 30 is out of balance
 a chain, height 3                          (left side two levels taller than the right)
                                            and rotates RIGHT about 30:
       30                                           20
      /                                            /  \
    20                  becomes                  10    30
   /                                           height 2
 10
```

A rotation changes three links and keeps the order rule (10 < 20 < 30 before and after). A **red-black tree** keeps the same promise with a colour bit per node and slightly looser rules, rebalancing less often. Neither is hard to *understand*; both are fiddly to *write*, with many cases, which is the reason the standard libraries of other languages provide one (§18.17).

## 18.8 The heap: a different kind of tree

A search tree keeps *everything* in order, and that costs links and rotations. Many programs need much less: only to know the **smallest** item, to remove it, and to add new items in any order. A turn order in a game, the next event of a simulation, the next process to run: each repeatedly asks "what is next?". That is a **priority queue**, and the structure behind it, the **binary heap**, needs no links at all.

A heap is a complete binary tree (every level is full, except perhaps the last, which is filled from the left) stored **level by level in an array**. The shape is fixed by the count, so the links are *arithmetic*:

```text
   parent of i :  (i - 1) / 2             left child of i :  2i + 1             right child of i :  2i + 2

   index:    0    1    2    3    4    5    6    7
   level 0:  [0]
   level 1:       [1]  [2]
   level 2:                 [3]  [4]  [5]  [6]
   level 3:                                     [7]  ...        children of 1 are 3 and 4;  of 2 are 5 and 6;  of 3 are 7 and 8
```

It has one rule, the **heap rule**: every element is *less than or equal to* both of its children. Nothing else is promised. The smallest element is at index 0, because everything is at least as big as the root by the rule applied down any path. The two subtrees of a node are *not* ordered against each other (that is why the heap is cheap to keep), so a heap is not sorted, and you cannot search it quickly. [`draw.py heap`](draw.py) shows an array of seven numbers and the tree it stands for:

<!-- run: python3 draw.py heap "2 5 3 9 6 4 8" -->
```text
the heap:
index:     0    1    2    3    4    5    6
value:     2    5    3    9    6    4    8

                     2
               /            \
         5                       3
      /      \                /      \
   9           6           4           8
```

Check the rule by hand: 2 ≤ 5 and 3; 5 ≤ 9 and 6; 3 ≤ 4 and 8. The library's element is eight bytes, two 32-bit numbers: the **priority**, which decides the order (smaller comes out first), and the **payload**, which is whatever the caller wants back (an index, an id).

```text
 an element (8 bytes), in memory:                    the same 8 bytes, read as ONE 64-bit number:
 offset   0    1    2    3    4    5    6    7
        +----+----+----+----+----+----+----+----+   the processor loads them with one `mov rax, [element]`:
        | payload (32 bits) | priority (32 bits)|   x86 is little-endian (Chapter 3), so the byte at offset 0
        +----+----+----+----+----+----+----+----+   is the LEAST significant:  rax = priority * 2^32 + payload
 e.g. priority 5, payload 7:  07 00 00 00 05 00 00 00   =  0x0000_0005_0000_0007
```

That layout was chosen on purpose. The heap compares **whole 64-bit numbers, unsigned**, with a single `cmp`. A smaller priority is a smaller number, whatever the payload; and for *equal* priorities the smaller payload wins. The tie-break comes for free and is the same every time. `heap` prints its layout:

<!-- run: printf 'l\n' | ./heap -->
```text
$ printf 'l\n' | ./heap
element: payload at 0 (4 bytes), priority at 4 (4 bytes), 8 bytes in all
```
<!-- expect: printf 'l\n' | ./heap => element: payload at 0 (4 bytes), priority at 4 (4 bytes), 8 bytes in all -->

## 18.9 Push: sift up

To add an element, append it at the end of the array (the next free index, so the shape stays complete), and then repair the rule on the one path that can be wrong: from the new element up to the root. While the element is smaller than its parent, the parent moves down and the element takes its place. That is **sift-up**. Push 1 onto the heap above:

<!-- run: python3 draw.py push "2 5 3 9 6 4 8" 1 -->
```text
push 1: append it at index 7
index:     0    1    2    3    4    5    6    7
value:     2    5    3    9    6    4    8  (1)

                           2
                     /            \
               5                       3
            /      \                /      \
         9           6           4           8
      /
  (1)

step 1: parent 9 > 1, swap with index 3
index:     0    1    2    3    4    5    6    7
value:     2    5    3  (1)    6    4    8    9

                           2
                     /            \
               5                       3
            /      \                /      \
        (1)          6           4           8
      /
   9

step 2: parent 5 > 1, swap with index 1
index:     0    1    2    3    4    5    6    7
value:     2  (1)    3    5    6    4    8    9

                           2
                     /            \
              (1)                      3
            /      \                /      \
         5           6           4           8
      /
   9

step 3: parent 2 > 1, swap with index 0
index:     0    1    2    3    4    5    6    7
value:   (1)    2    3    5    6    4    8    9

                          (1)
                     /            \
               2                       3
            /      \                /      \
         5           6           4           8
      /
   9

done: reached the root
```

Three steps, one per level, ends at the root. The library does not swap: it picks the element up, leaves a *hole*, slides each parent down into the hole, and drops the element in once, at the end. That is fewer moves than swapping each time, and it is the code:

<!-- listing: ../../projects/ose-character-manager/lib/pq_functions.inc:58-75 -->
```asm
pq_sift_up:
    mov   esi, esi                  # zero-extend the index
    mov   rax, [rdi + rsi*8]        # the element being moved up
.Lpq_sift_up_loop:
    test  esi, esi
    jz    .Lpq_sift_up_place        # reached the root
    lea   ecx, [rsi - 1]
    shr   ecx, 1                    # the parent: (i - 1) / 2
    mov   rdx, [rdi + rcx*8]
    inc   qword ptr [rip + pq_cmps]
    cmp   rdx, rax
    jbe   .Lpq_sift_up_place        # parent <= element: the heap rule holds here
    mov   [rdi + rsi*8], rdx        # parent comes down into the hole
    mov   esi, ecx                  # the hole moves up
    jmp   .Lpq_sift_up_loop
.Lpq_sift_up_place:
    mov   [rdi + rsi*8], rax
    ret
```

Read the loop: `ecx` is the parent's index, `(i − 1) / 2`; `inc qword ptr [rip + pq_cmps]` counts the comparison; `cmp rdx, rax` / `jbe` stops as soon as the parent is not larger. The cost is at most the number of levels, about log<sub>2</sub> *n*, and often one comparison, because a random new element is more likely to belong near the bottom. With the program, and the heap printed by `s` (the array first, then the tree on its side):

<!-- run: printf 'B 2 5 3 9 6 4 8\ne 1 7\ns\n' | ./heap -->
```text
$ printf 'B 2 5 3 9 6 4 8\ne 1 7\ns\n' | ./heap
pushes: 7 elements, 6 comparisons
pushed 1:7
array: 1:7 2:0 3:2 5:1 6:4 4:5 8:6 9:3
        8:6
    3:2
        4:5
1:7
        6:4
    2:0
        5:1
            9:3
```

(`B` builds a heap by pushing each number in turn; the payload of each is its position in the list, so `2:0` is the number 2 from position 0. The 1 was pushed with payload 7.)

## 18.10 Pop: sift down

The smallest element is at index 0. To remove it, we cannot leave a hole in the root. So we take the **last** element of the array (which keeps the shape complete), put it at the root, shrink the array by one, and repair the rule on the one path that can be wrong, from the root *down*. At each step the element is compared with its **smaller child**. If the element is not larger, it stays. Otherwise the smaller child moves up and the element goes on down. That is **sift-down**. Pop from the heap we just made:

<!-- run: python3 draw.py pop "1 2 3 5 6 4 8 9" -->
```text
pop: the smallest, 1, is at the root
index:     0    1    2    3    4    5    6    7
value:   (1)    2    3    5    6    4    8    9

                          (1)
                     /            \
               2                       3
            /      \                /      \
         5           6           4           8
      /
   9

the last element moves to the root
index:     0    1    2    3    4    5    6
value:   (9)    2    3    5    6    4    8

                    (9)
               /            \
         2                       3
      /      \                /      \
   5           6           4           8

step 1: swap with the smaller child, index 1
index:     0    1    2    3    4    5    6
value:     2  (9)    3    5    6    4    8

                     2
               /            \
        (9)                      3
      /      \                /      \
   5           6           4           8

step 2: swap with the smaller child, index 3
index:     0    1    2    3    4    5    6
value:     2    5    3  (9)    6    4    8

                     2
               /            \
         5                       3
      /      \                /      \
  (9)          6           4           8

done: no child is smaller
```

Notice *which child*. At the first step the children of the root were 2 and 3, and 9 swapped with 2, the smaller one. Had it swapped with 3, the 2 would now be below the 3 and the rule would be broken at the root. **A sift-down that looks at only one child is wrong**, and it is wrong only some of the time, which is why this chapter's broken program (§18.17) is exactly that mistake. Here is the library's sift-down; the two comparisons per level are the *two children against each other* and then *the element against the smaller child*:

<!-- listing: ../../projects/ose-character-manager/lib/pq_functions.inc:78-104 -->
```asm
pq_sift_down:
    mov   edx, edx
    mov   esi, esi
    mov   rax, [rdi + rdx*8]        # the element being moved down
.Lpq_sift_down_loop:
    lea   ecx, [rdx*2 + 1]          # left child
    cmp   ecx, esi
    jae   .Lpq_sift_down_place      # no children: done
    lea   r8d, [rcx + 1]            # right child
    cmp   r8d, esi
    jae   .Lpq_sift_down_one        # only a left child
    mov   r9, [rdi + rcx*8]
    inc   qword ptr [rip + pq_cmps]
    cmp   [rdi + r8*8], r9
    jae   .Lpq_sift_down_one        # right >= left: the left child is the smaller
    mov   ecx, r8d                  # the right child is the smaller
.Lpq_sift_down_one:
    mov   r9, [rdi + rcx*8]         # the smaller child
    inc   qword ptr [rip + pq_cmps]
    cmp   rax, r9
    jbe   .Lpq_sift_down_place      # element <= smaller child: the heap rule holds here
    mov   [rdi + rdx*8], r9         # the child comes up into the hole
    mov   edx, ecx                  # the hole moves down
    jmp   .Lpq_sift_down_loop
.Lpq_sift_down_place:
    mov   [rdi + rdx*8], rax
    ret
```

The cost is at most two comparisons per level, again about log<sub>2</sub> *n* levels: popping from a heap of a million elements takes at most about 40 comparisons. With the program:

<!-- run: printf 'B 2 5 3 9 6 4 8\ne 1 7\nx\ns\n' | ./heap | tail -9 -->
```text
$ printf 'B 2 5 3 9 6 4 8\ne 1 7\nx\ns\n' | ./heap | tail -9
popped 1:7
array: 2:0 5:1 3:2 9:3 6:4 4:5 8:6
        8:6
    3:2
        4:5
2:0
        6:4
    5:1
        9:3
```

The `x` popped the 1 and `s` shows the original seven numbers again.

## 18.11 Building a heap in one pass: heapify

To make a heap from *n* numbers already in an array, you could push them one at a time, *n* pushes of up to log<sub>2</sub> *n* steps. There is a faster way. A single element is already a heap. So half of the array (the second half, the leaves) already satisfies the rule. Start at the *last parent*, index *n*/2 − 1, sift it down, and work **backwards** to index 0. Each sift-down finds both of its subtrees already heaps (they were repaired before it), so one sift-down is all it needs.

```text
 n = 15 elements:             cost of one sift-down is at most the HEIGHT below the node
   level 0:   1 node            sinks up to 3 levels
   level 1:   2 nodes           sinks up to 2 levels
   level 2:   4 nodes           sinks up to 1 level
   level 3:   8 nodes (the leaves, half the array)   cost 0: they are skipped
   total levels sunk, at most:  1*3 + 2*2 + 4*1 + 8*0 = 11       ... and in general below n
```

Most nodes are near the bottom, where there is almost nothing left to sink through. The sum of all the work is *proportional to n*, not *n* log *n*. `pq_heapify` is that loop, and `pq_load` copies an array in and heapifies it. In `heap`, `b` builds with one `pq_load`, `B` with one push per number, and both report the comparisons the library counted. On the nine numbers `9 4 7 1 8 2 6 3 5`:

<!-- run: printf 'b 9 4 7 1 8 2 6 3 5\nB 9 4 7 1 8 2 6 3 5\n' | ./heap -->
```text
$ printf 'b 9 4 7 1 8 2 6 3 5\nB 9 4 7 1 8 2 6 3 5\n' | ./heap
heapify: 9 elements, 14 comparisons
pushes: 9 elements, 12 comparisons
```

Honestly: for this input the *pushes* are cheaper, 12 comparisons against 14. Heapify's advantage is the **guarantee**, not a win on every input. Pushing has a best case (already ascending: each push is one comparison) and a very bad one; heapify never costs more than about 2*n* comparisons. With 64 numbers in three orders:

<!-- run: python3 -c 'print("b", *range(1,65)); print("B", *range(1,65))' | ./heap -->
```text
$ python3 -c 'print("b", *range(1,65)); print("B", *range(1,65))' | ./heap
heapify: 64 elements, 63 comparisons
pushes: 64 elements, 63 comparisons
```
<!-- run: python3 -c 'print("b", *range(64,0,-1)); print("B", *range(64,0,-1))' | ./heap -->
```text
$ python3 -c 'print("b", *range(64,0,-1)); print("B", *range(64,0,-1))' | ./heap
heapify: 64 elements, 116 comparisons
pushes: 64 elements, 264 comparisons
```
<!-- run: python3 -c 'import random; v=list(range(1,65)); random.Random(5).shuffle(v); print("b",*v); print("B",*v)' | ./heap -->
```text
$ python3 -c 'import random; v=list(range(1,65)); random.Random(5).shuffle(v); print("b",*v); print("B",*v)' | ./heap
heapify: 64 elements, 112 comparisons
pushes: 64 elements, 138 comparisons
```
<!-- expect: python3 -c 'print("b", *range(64,0,-1)); print("B", *range(64,0,-1))' | ./heap => pushes: 64 elements, 264 comparisons -->

Ascending input: a tie at 63. Descending input, the worst case for pushing (every new element climbs to the root): 264 comparisons by pushing, 116 by heapify. Shuffled: 138 against 112. So `pq_load` exists, and it is also the first half of the next section.

## 18.12 Heapsort

A heap hands out its elements smallest first, so a sort is: build a heap, then pop everything. **Heapsort** does it with **no extra memory**. Heapify the array. Then, *n* − 1 times, swap the root (the smallest of what is left) with the last element of the heap, shrink the heap by one, and sift the new root down. The array divides into a heap on the left and a sorted part on the right that grows from the end:

```text
 [ heap ........................ ][ sorted: the smallest of all, then the next smallest ... ]
   swap root <-> last of the heap, shrink the heap by one, sift the root down:
 [ heap ....................... ][ x ][ sorted ... ]
```

Because a *min*-heap puts the smallest element at the end each time, the array comes out in **descending** order, which is the order `pq_heapsort_desc` promises. The `o` command heapsorts a copy of the queue's array and prints it:

<!-- run: printf 'b 9 4 7 1 8 2 6 3 5\no\n' | ./heap | tail -2 -->
```text
$ printf 'b 9 4 7 1 8 2 6 3 5\no\n' | ./heap | tail -2
heapsort, largest first: 9:0 8:4 7:2 6:6 5:8 4:1 3:7 2:5 1:3
heapsort: 9 elements, 28 comparisons
```

The 28 comparisons are the 14 of the heapify plus 14 for the eight sift-downs that follow. Heapsort is O(*n* log *n*) *always*, with no bad input and no extra memory, which is its selling point. Its weakness is that it jumps around the array, so it is usually slower than quicksort in practice (Chapter 20 is about sorting).

## 18.13 What a priority queue is for

A priority queue is a *queue* (Chapter 15) in which the next item out is not the oldest but the **most urgent**. Whenever a program asks "what should I handle next?" and the answer depends on a number, this is the structure: an operating-system scheduler, a network simulator's next event, Dijkstra's shortest-path search, a game's turn order. In the library:

| Operation | Function | Cost |
|---|---|---|
| add an item | `pq_push(pq, priority, payload)` | O(log *n*) |
| look at the most urgent | `pq_peek(pq)` | O(1) |
| remove the most urgent | `pq_pop(pq, out)` | O(log *n*) |
| build from *n* items | `pq_load(pq, array, n)` | O(*n*) |
| sort an array in place | `pq_heapsort_desc(array, n)` | O(*n* log *n*) |

The data is a `vec` of 8-byte elements: no node allocations, no links, one cache line holds eight elements. `pq_sift_up`, `pq_sift_down` and `pq_heapify` take a *raw array*, so the same code works on any array of (priority, payload) pairs, with or without a queue around it.

## 18.14 OSE milestone: initiative order and alphabetical names

The project's stage for this chapter is [`ch18-initiative`](../../projects/ose-character-manager/ch18-initiative/), the Chapter 16 program (its party is columns) plus two commands, each of which uses one of this chapter's structures on the party it already has. Chapters 21 to 24 keep building on Chapter 15's records, as Chapter 16 explained; this stage is a branch that shows the two structures at work, and every other command behaves exactly as before (Chapter 16's 27 session tests pass unchanged, with the two new menu lines removed from the output before comparing).

**`i`: initiative.** In many tabletop games, each round, everyone rolls a die, adds a bonus, and acts in order of the total, highest first. The command rolls 1d6 for every character, adds the DEX modifier (the book's simplified rule, Chapter 5: −1, 0 or +1) and prints the turn order:

<!-- run: make -s -C ../../projects/ose-character-manager/ch18-initiative character > /dev/null && printf '5\n12345\ni\ni\nq\n' | ../../projects/ose-character-manager/ch18-initiative/character | sed 's/^> //' | sed -n '/^Initiative/,/^$/p' -->
```text
$ printf '5\n12345\ni\ni\nq\n' | ./character   # (menus left out)
Initiative order (1d6 plus the DEX modifier, highest first):
1. Brannoc Thistledown (1d6 = 5, DEX modifier +0) = 5
2. Pip Underbough (1d6 = 3, DEX modifier +1) = 4
3. Isolde Verrane (1d6 = 3, DEX modifier +0) = 3
4. Zenobar the Grey (1d6 = 1, DEX modifier +0) = 1

Initiative order (1d6 plus the DEX modifier, highest first):
1. Isolde Verrane (1d6 = 6, DEX modifier +0) = 6
2. Zenobar the Grey (1d6 = 5, DEX modifier +0) = 5
3. Brannoc Thistledown (1d6 = 3, DEX modifier +0) = 3
4. Pip Underbough (1d6 = 2, DEX modifier +1) = 3
```

(`5` and `12345` set the random seed, so the rolls repeat; Chapter 11.) The program puts each character in the priority queue and pops them all. Three details are worth reading. The queue pops the *smallest* first, so the **priority is 255 − total**; the highest total becomes the smallest priority. The **payload packs three small numbers into 32 bits**, so nothing about the character is copied into the queue:

```text
 payload (32 bits) = party index << 8  |  roll << 2  |  (modifier + 1)

 bit:   31                          8   7 6 5   4 3 2   1 0
       +-----------------------------+-------+-------+-----+
       |   party index (24 bits)     | unused|  roll |mod+1|
       +-----------------------------+-------+-------+-----+
                                      3 bits  3 bits 2 bits
```

And **ties are settled by the party index**, with no special code: two characters with the same total have the same priority, so the heap compares their payloads, and the party index is the most significant part. In the *second* initiative above, Brannoc (index 0) and Pip (index 2) both total 3, and Brannoc comes first. The code that does the packing, in `character.asm`:

<!-- listing: ../../projects/ose-character-manager/ch18-initiative/character.asm:934-950 -->
```asm
    call  roll_dice                 # 1d6
    mov   r12d, eax
    mov   rax, [rip + party + party.scores + vec.data]
    imul  ecx, ebx, ABILITY_COUNT
    movzx edi, byte ptr [rax + rcx + 3]     # the DEX score of character ebx: the fourth of the six
    call  modifier                  # -1, 0, or +1
    lea   r13d, [r12 + rax]         # total = roll + modifier
    mov   esi, 255
    sub   esi, r13d                 # priority
    lea   edx, [rax + 1]            # modifier + 1: 0, 1, or 2
    shl   r12d, 2
    or    edx, r12d
    mov   ecx, ebx
    shl   ecx, 8
    or    edx, ecx                  # payload
    mov   rdi, rsp
    call  pq_push
```

(The index has 24 bits, so this command is limited to 16,777,216 characters; a party that large would have run out of memory long before, since each character is 52 bytes, but the limit is a number written down here, not a surprise.)

**`n`: names in alphabetical order.** The party's *indexes* go into a binary search tree whose **comparator reads the name column** (§18.3); an in-order walk (`tree_inorder`, with its explicit stack) then prints them in name order. The tree holds numbers, and the names never move:

<!-- listing: ../../projects/ose-character-manager/ch18-initiative/character.asm:793-827 -->
```asm
cmp_names:
    mov   r8, [rip + party + party.name + vec.data]
    imul  eax, edi, NAME_ENTRY
    lea   r9, [r8 + rax]            # r9 = name a: a length byte, then the characters
    imul  eax, esi, NAME_ENTRY
    lea   r10, [r8 + rax]           # r10 = name b
    movzx r8d, byte ptr [r9]
    movzx r11d, byte ptr [r10]
    cmp   r11d, r8d
    cmovb r8d, r11d                 # r8 = the length of the shorter name
    xor   ecx, ecx
.Lcmp_names_next:
    cmp   ecx, r8d
    jae   .Lcmp_names_prefix        # equal so far: the shorter name comes first
    movzx eax, byte ptr [r9 + rcx + 1]
    movzx edx, byte ptr [r10 + rcx + 1]
    lea   edi, [rax - 'A']
    cmp   edi, 25
    ja    .Lcmp_names_a_done
    add   eax, 32                   # fold A-Z to a-z
.Lcmp_names_a_done:
    lea   edi, [rdx - 'A']
    cmp   edi, 25
    ja    .Lcmp_names_b_done
    add   edx, 32
.Lcmp_names_b_done:
    inc   ecx
    sub   eax, edx
    jz    .Lcmp_names_next
    ret                             # the first difference decides (eax = a - b, negative or positive)
.Lcmp_names_prefix:
    movzx eax, byte ptr [r9]
    movzx edx, byte ptr [r10]
    sub   eax, edx                  # compare the lengths
    ret
```

The comparator ignores upper and lower case (the same folding as the search of Chapter 16) and compares the common prefix byte by byte; if one name is a prefix of the other, the shorter comes first. Equal names compare equal and the tree sends equal keys right, so the walk returns them in party order. The default party's names are already in alphabetical order, so the first thing the command shows is the tree of §18.7 in action:

<!-- run: printf 'n\nq\n' | ../../projects/ose-character-manager/ch18-initiative/character | sed 's/^> //' | sed -n '/^Names/,/^(binary/p' -->
```text
$ printf 'n\nq\n' | ./character   # (menus left out)
Names in alphabetical order:
1. Brannoc Thistledown (party position 1)
2. Isolde Verrane (party position 2)
3. Pip Underbough (party position 3)
4. Zenobar the Grey (party position 4)
(binary search tree: 4 nodes, height 4)
```
<!-- expect: printf 'n\nq\n' | ../../projects/ose-character-manager/ch18-initiative/character | sed 's/^> //' | sed -n '/^Names/,/^(binary/p' => (binary search tree: 4 nodes, height 4) -->

Four nodes, **height 4**: a chain, because the characters were inserted in sorted order. It is only four characters, so the cost is nothing. With a hundred sorted names it would be the *n*(*n*−1)/2 = 4,950 comparisons of §18.7, and the fix is the one this chapter named: not to insert in sorted order (shuffle first), or to use a balanced tree. Add `Alder` and `alder` and `AL` and they land in their places, in a tree that is no longer a chain: that is `tests/new/names-cases-and-ties`.

**How it is tested.** `make test` in the stage directory (a) runs all 27 of Chapter 16's session tests, unchanged; (b) runs 7 new sessions (`tests/new/`); (c) runs 8 random sessions of 400 commands against a Python model that has its *own copy of the random-number generator*, so it predicts every roll, every turn order and every tree height, not just their ranges; and (d) runs two **controls**: programs built from copies of the library with one planted bug (the tree sending equal keys left, the heap's sift-down following only the left child) that the same tests must reject, and do.

## 18.15 Guided exercises

Solutions are in [`exercises/solutions/ch18/`](../../exercises/solutions/ch18/) (SPOILERS; `check_ch18.py` there builds and checks every one).

1. **By hand.** Insert 50, 30, 70, 20, 40, 60, 80 into an empty tree and draw it; then insert 20, 30, 40, 50, 60, 70, 80 and draw that. What are the heights? Check both with `bst` and its `h` command.
2. **Where is it?** Write `level_of(tree, key)`, which follows the links itself (no `tree_find`) and returns the level of a key (1 for the root) or 0 if it is absent. Wrap it in a small program with the commands `i K` and `w K`.
3. **Delete by hand.** Start from the tree of exercise 1 (the full one). Delete 20, then 30, then 50. Before running anything, write down the table `v` will print after each deletion. Which deletion is which case?
4. **A max-heap.** Change the library's heap so that the *largest* element comes out first. How many comparisons have to change? Write `pq_functions` as a max-heap and run it under the `heap` driver.
5. **Heapify against pushes.** With `b` and `B`, count the comparisons for 64 numbers in ascending order, descending order, and shuffled. Explain why pushes win on one of them and lose on another, and why heapify never loses by much.
6. **How deep can recursion go?** Run `ulimit -s 64` and insert 1, 2, 3, ... *N* into `bst`; find by experiment the largest *N* for which `r` survives. Compute what 64 KiB and 32 bytes per call predict, and say why the measured number is lower.

## 18.16 Independent challenge

**The K largest of a stream.** Read numbers one per line; the stream might be a billion lines, so you cannot keep them all. Keep only the *K* largest seen so far, using a heap of at most *K* numbers, and print them largest first on request. Hint: which end of a *min*-heap is the *smallest* of the *K* you are keeping, and what should you do with a new number that is not larger than it? Commands: `k N` (keep *N*; start with 3), `a V` (offer the number *V*), `t` (print the numbers kept, largest first, and how many were seen). Memory must stay O(*K*), and each number must cost O(log *K*). A model that sorts everything and takes the first *K* is a good test: it is slow and obviously right.

## 18.17 Broken program

[`debugging/broken/18-heap-one-child/`](../../debugging/broken/18-heap-one-child/) is a min-heap of numbers in an array with `e N` (push), `x` (pop the smallest) and `p` (print). Pushing `9 4 7 1 8 2 6 3 5` and popping nine times should print `1 2 3 4 5 6 7 8 9`. It does not, and nothing crashes. Find out why, using the array printed by `p` after each pop, not the program's source (try short inputs first and see what the shortest failing one is). The diagnosis is in [`debugging/solutions/18-heap-one-child/`](../../debugging/solutions/18-heap-one-child/).

## 18.18 Documentation exercise

1. A heap of *n* elements has ⌊log<sub>2</sub> *n*⌋ + 1 levels, and ⌊log<sub>2</sub> *n*⌋ is the position of the highest 1 bit of *n*. The Intel SDM entry for **`BSR`** (bit scan reverse) computes that position. What does it leave in the destination, and what does it set, when the source is 0? Write a function that returns the number of levels for any *n*, including 0, and test it on 0, 1, 2, 3, 4, 7, 8, and 4,294,967,295.
2. The same manual has **`LZCNT`** (count leading zeros). How does it treat a source of 0 differently, and why can it only be used when the processor supports it (CPUID bit)? Would you use it in a program meant to run on any x86-64 processor?
3. Python's [`heapq` documentation](https://docs.python.org/3/library/heapq.html) lists `heapreplace` and `heappushpop`. Which does the same thing as the replacement step of the top-*K* challenge (overwrite the root and sift down), and which line of your solution is the equivalent?

## 18.19 Summary

- A **binary search tree** keeps keys in order without sliding anything: smaller goes left, larger-or-equal goes right. Search, insert and delete cost the **height** of the tree.
- Nodes in an array with **indices** as links (not pointers) keep the nodes together, survive the array moving, and make "no child" an ordinary number. Deleted slots go on a **free list**.
- **Deleting** has three cases: no child, one child (splice it out), two children (copy the successor's key and payload up, and cut the successor out).
- A recursive **in-order walk** costs one stack frame per level (32 bytes here); an **explicit stack** costs 4 bytes per level and lives on the heap. On a chain of 3,000 nodes the first needs 96,000 bytes and the second works where the first is killed.
- The **shape** decides the cost: 1,023 keys inserted in sorted order give height 1,023 and 522,753 comparisons; in a good order, height 10 and 8,194. **Balanced** trees (AVL, red-black, B-trees) rotate or split to keep the height near log<sub>2</sub> *n* for any input.
- A **binary heap** is a complete tree in an array: parent (*i* − 1) / 2, children 2*i* + 1 and 2*i* + 2. Its rule (each element ≤ its children) puts the smallest at the root and nothing else in order.
- **Sift-up** (push) and **sift-down** (pop, against the *smaller* child) each cost about log<sub>2</sub> *n*. **Heapify** builds a heap in O(*n*), and **heapsort** sorts in place in O(*n* log *n*).
- Packing the **priority and payload into one 64-bit number** makes ties break the same way every time with one `cmp`.
- The OSE stage `ch18-initiative` has a **turn order** from a priority queue (`i`) and **alphabetical names** from a search tree with a comparator that reads the name column (`n`), with a model that reproduces every roll and two controls that must fail.

## 18.20 Transfer: other languages

*Checked:* the code and results below come from the `ch18` files in [`reference/language-checks/`](../../../reference/language-checks/) (rerun with `make -f ch18.mk ch18` there); tested with GCC 15.2, rustc 1.98.1, Zig 0.17.1, Python 3.14.4. Timings are from a single run and vary; the counts are exact.

<!-- expect: make -s -C ../../../reference/language-checks -f ch18.mk ch18 => heapify of 9 numbers: 14 comparisons -->
<!-- expect: make -s -C ../../../reference/language-checks -f ch18.mk ch18 => 9 pushes: 12 comparisons -->
<!-- expect: make -s -C ../../../reference/language-checks -f ch18.mk ch18 => 1023 keys in sorted order: height 1023, 522753 comparisons -->
<!-- expect: make -s -C ../../../reference/language-checks -f ch18.mk ch18 => 1023 keys in balanced order: height 10, 8194 comparisons -->
<!-- expect: make -s -C ../../../reference/language-checks -f ch18.mk ch18 => pops [1, 2, 3, 4, 5, 6, 7, 8, 9] -->
<!-- expect: make -s -C ../../../reference/language-checks -f ch18.mk ch18 => heapq pops [1, 2, 3, 4, 5, 6, 7, 8, 9] -->
<!-- expect: make -s -C ../../../reference/language-checks -f ch18.mk ch18 => range(10..15) walks [10, 11, 12, 13, 14] in order -->
<!-- expect: make -s -C ../../../reference/language-checks -f ch18.mk ch18 => std.PriorityQueue pops: 1 2 3 4 5 6 7 8 9 -->
<!-- expect: make -s -C ../../../reference/language-checks -f ch18.mk ch18 => 1023 keys inserted in SORTED order, height < 60: true -->
<!-- expect: make -s -C ../../../reference/language-checks -f ch18.mk ch18 => heapq.nlargest(3, ...) = [9, 8, 7] -->

**C** has neither structure. The standard library gives you `qsort` and `bsearch` on arrays and nothing else, so the heap and the tree are yours to write. I wrote them (`ch18_tree_heap.c`) with the comparisons counted exactly as the assembly counts them, and the numbers are the assembly's: `heapify of 9 numbers: 14 comparisons` and `9 pushes: 12 comparisons`; and for 1,023 keys, `1023 keys in sorted order: height 1023, 522753 comparisons` against `1023 keys in balanced order: height 10, 8194 comparisons`. (A count is a property of the algorithm, not of the language.)

**Rust** ships a binary heap and a *balanced* ordered map, and neither is the structure you would have guessed. `BinaryHeap` is a **max**-heap; the idiom for a min-heap is to wrap the elements in `Reverse`, and with `Reverse((priority, payload))` it pops [1, 2, 3, 4, 5, 6, 7, 8, 9], with the payload breaking ties as ours does, because tuples compare field by field. Collecting an iterator into a `BinaryHeap` builds it with one heapify, as `pq_load` does. The ordered map, `BTreeMap`, is a **B-tree**, not a binary tree: each node holds several keys in an array (up to 11), so a search compares keys inside one or two cache lines instead of chasing one pointer per key. Inserting 1,000,000 *sorted* keys, the case that makes a plain binary tree quadratic (499,999,500,000 comparisons), took 44 ms in one run, and `range(10..15) walks [10, 11, 12, 13, 14] in order`. It is the Chapter 16 argument again: the design that wins is the one that matches the cache line.

**Zig** has `std.PriorityQueue(T, Context, compareFn)`, a binary heap that you give a comparison function and an allocator: `std.PriorityQueue pops: 1 2 3 4 5 6 7 8 9`. And, unlike the other languages here, its standard library contains a plain-looking **binary search tree**: `std.Treap`, in which every node also gets a *random priority*, and the tree obeys the search rule on the keys *and* the heap rule on the priorities at once. That makes its shape the shape of a random insertion order *whatever order the keys really come in*: `1023 keys inserted in SORTED order, height < 60: true` (the exact height varies from run to run, because the priorities are random), not 1,023. The nodes are **intrusive**, as in Chapter 15: the node struct is a field you put inside your own record, so the library allocates nothing.

**Python** has `heapq`, a binary min-heap kept in an ordinary list (`heapq.heappush`, `heappop`, and `heapify`, which is O(*n*) like ours): `heapq pops [1, 2, 3, 4, 5, 6, 7, 8, 9]`. The independent challenge is one call: `heapq.nlargest(3, ...) = [9, 8, 7]`. Python has no tree, and `bisect.insort` on a sorted list plays its part: binary search to find the place (O(log *n*)) and then a slide of everything after it (O(*n*)), which is exactly the cost this chapter's first paragraph set out to avoid, and for a few thousand items it is also faster than a tree, because the slide is one `memmove`.

The pattern across languages: **the heap is universal and nearly identical everywhere** (it is simple, and it is the right structure), while **the search tree is where languages differ**: Rust gives a B-tree, Zig a treap, C nothing, Python a sorted list. They differ because the plain binary search tree has the weakness of §18.7 and balanced trees are fiddly to write. In assembly you choose, and now you know what each choice costs.

**OSE milestone:** `ch18-initiative` adds `i` (a turn order from a priority queue whose elements pack the party index, the roll and the modifier into 32 bits) and `n` (alphabetical names from a binary search tree whose comparator reads the name column); 27 of Chapter 16's session tests, 7 new ones, 8 random sessions against a model with its own random-number generator, and 2 controls pass.
