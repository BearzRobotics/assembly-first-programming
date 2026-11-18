# Chapter 15 — Data Structures

**Prerequisites:** Chapters 7 (arrays), 9 (functions and the stack), 12 (records), 13 (counting cost), and 14 (dynamic memory).

**By the end of this chapter you can:**
- Describe a data structure by the **operations** it offers and what each one costs, not by how it is stored.
- Use a **stack** (last in, first out), and explain why "most recent first" is the rule that bracket matching, function calls, and undo all share.
- Build a **queue** (first in, first out) in a **ring buffer**, and explain why the buffer size must be a power of two for the `AND` trick.
- Use a **dynamic array** (`vec`) and state its rules, including why you keep an **index**, not an address.
- Build a **singly linked list** with nodes from a pool, and reverse it in place.
- Choose between an array and a linked list by measuring, and explain the measurements.
- Give the OSE party a "current character", removal by name, and an undo stack (Checkpoint D).

## 15.1 Operations first

Until now we have said "an array of four characters" and "four records in a row". That describes *where the bytes are*. A **data structure** is described better by what you can **do** with it:

| Structure | Operations it offers | The rule |
|---|---|---|
| **Stack** | `push` an item, `pop` the newest | last in, first out (LIFO) |
| **Queue** | `enqueue` an item, `dequeue` the oldest | first in, first out (FIFO) |
| **Dynamic array** | `get` by index, `push` at the end, `insert` and `remove` anywhere | items sit side by side, so index *i* is one multiplication away |
| **Linked list** | insert or remove at a known place, walk from item to item | each item says where the next one is |

The same stack can be built from an array, from a list, or from the hardware stack of Chapter 9. What changes between those choices is **cost**: how many steps `get`, `insert`, and `remove` take for *n* items (Chapter 13's counting). So this chapter builds each structure, shows it working, and then measures.

All the programs are in this directory (`make` builds them, `make test` runs the tests), and they share one growable array, `vec`, from [`lib/vec.inc`](../../projects/ose-character-manager/lib/vec.inc), which is introduced in §15.4. We start with the two structures that restrict what you may do, because the restriction is the point.

## 15.2 The stack

A stack is a pile of plates: you add to the top and take from the top. You already know one. The hardware stack of Chapter 9 holds return addresses so that `ret` goes back to the *most recent* `call`: the last function entered is the first one left. The same "most recent first" rule decides whether brackets match.

> `([{}])` is balanced. `([)]` is not: the `)` arrives while the most recent open bracket is `[`.

To check a line, **push each opener**; at each closer, **pop** and see whether it is the opener that closer needs. If it is not, or if the stack is empty, or if anything is left over at the end, the line is wrong. File: [`brackets.asm`](brackets.asm). It reads lines and reports the first problem, by position:

<!-- run: printf '([]{})\n([)]\n(\n' | ./brackets -->
```console
$ printf '([]{})\n([)]\n(\n' | ./brackets
balanced
not balanced: ')' at position 3 does not match '[' from position 2
not balanced: '(' at position 1 is never closed
```

Inside, the stack is a `vec` of 8-byte entries (the position and the bracket character). The three lines that matter are the push, the pop, and the compare:

```gas
.Lcheck_line_open:
    ...
    call  vec_push                  # PUSH
    jmp   .Lcheck_line_advance
.Lcheck_line_close:
    ...
    call  vec_pop                   # POP the most recent open opener
    test  eax, eax
    jz    .Lcheck_line_unexpected   # nothing open: this closer has no opener
    cmp   [rsp + 4], r15d           # is it the opener this closer needs?
    jne   .Lcheck_line_mismatch
```

The whole algorithm is one pass over the line, one push or pop per bracket: its cost is proportional to the line length. No other order of checking would work, because what a closer must match is *whatever was opened last and not yet closed*, and that is exactly what the top of a stack is.

Stacks appear wherever work must be undone in reverse order: function calls, a text editor's undo (the OSE manager's undo in §15.7 is a stack), the "back" button of a browser, and evaluating an expression written in postfix (Exercise 3).

## 15.3 The queue: a ring buffer

A queue is a line at a shop: the first to arrive is the first served. A queue could be a `vec`, enqueuing with `vec_push` and dequeuing with `vec_remove(0)`, but `vec_remove(0)` slides every other item down one place, so each dequeue costs *n* steps. A **ring buffer** avoids moving anything. File: [`ring.asm`](ring.asm).

The buffer has a fixed number of slots (eight). Two numbers describe the queue: **`head`**, the index of the oldest item, and **`count`**, how many items there are. A new item goes into slot `(head + count) mod 8`; the oldest comes out of slot `head`, and then `head` moves on by one. When an index reaches the last slot it **wraps** back to slot 0, which is why it is a *ring*: items never move, only the two numbers do.

```text
slots:   [ 0 ][ 0 ][ 3 ][ 4 ][ 5 ][ 6 ][ 0 ][ 0 ]        head = 2, count = 4
                      ^ oldest                           next item goes to slot (2 + 4) mod 8 = 6
```

The "mod 8" is where the tricks of earlier chapters pay off. Taking a number modulo a power of two keeps only its low bits, so `mod 8` is `AND 7` (Chapter 5, `and` as a mask):

<!-- listing: ring.asm:32-42 -->
```gas
# enqueue(edi = value) -> eax = 1, or 0 if the queue is full
enqueue:
    mov   eax, [rip + count]
    cmp   eax, offset SLOTS
    jae   .Lenqueue_full
    add   eax, [rip + head]
    and   eax, offset SLOTS - 1     # (head + count) mod SLOTS
    mov   [slots + rax*4], edi
    inc   dword ptr [rip + count]
    mov   eax, 1
    ret
```

One `and` instead of a division. Keeping `count` separately also solves an old puzzle: with only a head and a tail index, a full ring and an empty ring look the same (the two indexes are equal). With `count`, empty is `count = 0` and full is `count = SLOTS`.

<!-- run: printf 'e 5\ne 6\nd\ne 7\np\n' | ./ring -->
```console
$ printf 'e 5\ne 6\nd\ne 7\np\n' | ./ring
enqueued 5
enqueued 6
dequeued 5
enqueued 7
queue: 6 7
```

**It only works for powers of two.** The mask `SLOTS - 1` is all ones (`0b111` for 8) only when `SLOTS` is a power of two. For 4 and for 16 the program works unchanged apart from the number (I tested both against an independent model on 3,000 random commands); for 6 it breaks, quietly. §15.10 is that broken program.

## 15.4 The dynamic array: `vec`

Chapter 14 showed how to grow an array by doubling. The OSE manager, the bracket checker, and the list pool all need the same thing, so it is now a small library: [`lib/vec.inc`](../../projects/ose-character-manager/lib/vec.inc) (the layout and macros) and [`lib/vec_functions.inc`](../../projects/ose-character-manager/lib/vec_functions.inc) (the code). A **vec** is a 24-byte record, built with the offset constants of Chapter 12, that *describes* an array living on the heap:

| Field | Size | Meaning |
|---|---|---|
| `vec.data` | 8 | address of the element storage (0 while empty) |
| `vec.len` | 4 | how many elements are stored |
| `vec.cap` | 4 | how many fit before the storage must grow |
| `vec.elem` | 4 | the size of one element in bytes, fixed when the vec is created |

Elements are **copied** in and out, so a vec can hold bytes, numbers, or whole 52-byte character records. The storage doubles when full, starting at four elements. The functions, all taking the address of the vec in `rdi` (System V convention, Chapter 9):

| Function | What it does | Cost |
|---|---|---|
| `vec_init(vec, elem_size)` | make an empty vec | O(1) |
| `vec_push(vec, &item)` → address of the stored copy, or 0 | append at the end; grows if full | O(1) on average |
| `vec_pop(vec, &where)` → 1 or 0 | remove the last element, copying it out | O(1) |
| `vec_get(vec, i)` → address, or 0 if `i` is too big | find element *i* | O(1) |
| `vec_insert(vec, i, &item)` → address, or 0 | insert before index *i*, sliding the rest up | O(*n*) |
| `vec_remove(vec, i)` → 1 or 0 | remove element *i*, sliding the rest down | O(*n*) |
| `vec_free(vec)` | give the storage back | O(1) |

The insert and remove costs are the same observation as the queue's: items sit side by side, so making or closing a gap means moving everything after it. The move is a `rep movsb` (Chapter 8's string instructions), run **backward** with the direction flag set when the ranges overlap.

**The rule that matters most.** `vec_get`, `vec_push`, and `vec_insert` return the *address* of an element inside the storage. That address is valid only until the next call that can grow or shrink the vec, because growing may **move** the whole block (Chapter 14). Keep the **index** and call `vec_get` again each time you need the address. The broken program of Chapter 14 was this mistake; here it is a stated rule of the library.

[`vec_test.asm`](vec_test.asm) checks each promise the table makes, and prints `ok` or `FAIL` for each:

<!-- run: ./vec_test -->
```console
$ ./vec_test
ok    100 pushes: length 100, capacity 128 (4, 8, 16, ... doubling)
ok    elements come back in the order they were pushed
ok    get with an index past the end returns 0
ok    pop returns the last element; pop with no destination discards it
ok    remove(0) slides everything down: 2, 3, 4, ...
ok    removing the last element works; removing past the end fails
ok    insert(0, x) puts x first and slides the rest up, in order
ok    insert(length, x) appends
ok    insert past the end fails and changes nothing
ok    insert in the middle keeps both halves in order
ok    52-byte records: push, get, remove, and insert copy whole records
ok    pop on an empty vec returns 0
ok    vec_free empties the vec; it can be used again
```

There are 13 checks in all, and `make test` requires all 13. The bracket checker above is a stack made from `vec_push` and `vec_pop`, the two operations that are O(1), and nothing else.

## 15.5 The linked list

A vec keeps its items side by side. A **linked list** does the opposite: each item lives wherever it likes and carries the address of the next one. File: [`lists.asm`](lists.asm). A node is 16 bytes:

```text
[ next: 8 bytes, the address of the next node (0 = the end) ][ value: 4 bytes ][ 4 unused ]
```

built, like every record since Chapter 12, from named offsets:

<!-- listing: lists.asm:22-24 -->
```gas
.equ node.next, 0
.equ node.value, node.next + 8
.equ node_size, ((node.value + 4) + 7) & ~7 # node_size = 16 (rounded up to a multiple of 8)
```

The list itself is nothing but `head`, the address of the first node (0 for an empty list). Adding at the front is two stores. The new node points at the old first node, and then becomes the first node:

```gas
    mov   [rax + node.value], ebx
    mov   rdx, [rip + head]
    mov   [rax + node.next], rdx    # the new node points at the old first node ...
    mov   [rip + head], rax         # ... and becomes the first one
```

No other node moves, however long the list is. Removing is as cheap once you have found the node: rewrite one link so the previous node skips it. The price is **reaching** a node. There is no arithmetic that jumps to the *n*-th one; you start at `head` and follow *n* links. The program reports how far it walked (`ok (walked 2 nodes)`), so the cost can be seen:

<!-- run: printf 'f 1\nf 2\nb 3\np\nv\np\nr 2\np\n' | ./lists -->
```console
$ printf 'f 1\nf 2\nb 3\np\nv\np\nr 2\np\n' | ./lists
ok
ok
ok (walked 2 nodes)
list: 2 1 3
reversed
list: 3 1 2
removed (checked 3 nodes)
list: 3 1
```

(`f` pushes at the front, `b` appends at the back, which must first walk to the end; `r N` removes the first node holding *N*, and `v` reverses the list.) **Reversing in place** shows what a list can do that an array cannot do cheaply: it changes every link once, with no copying of values:

<!-- listing: lists.asm:188-200 -->
```gas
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
```

**Where the nodes come from.** Calling the allocator for every 16-byte node would make a system call or at least a header's worth of overhead per node. Instead `lists.asm` asks the allocator for one big block, cuts it into nodes, and chains the unused ones into a **free list**, which is itself a linked list: each free node's `next` points at the next free node. `node_new` takes the first free node and `node_free` puts one back, in two or three instructions each. This is called a **pool**. It also makes the ownership rule of Chapter 14 easy to state: the pool owns the big blocks, and `free_pool` gives them all back at the end.

The test (`make test`) runs the list against an independent Python model on 6,000 random commands, and the outputs are identical.

## 15.6 Array or list? Measure it

The text above gives the costs in words. [`compare.asm`](compare.asm) measures them: one source file, built into four programs with the `--defsym` option of Chapter 14.

| Program | What it does | Expected cost |
|---|---|---|
| `compare_arrays_front` | insert *N* numbers, each at the **front** of an array | every insert slides all the others: O(*n*²) |
| `compare_list_front` | insert *N* numbers, each at the front of a list | two stores per insert: O(*n*) |
| `compare_arrays_index` | build an array, then add up its items **by index** | index *i* is one multiplication: O(*n*) |
| `compare_list_index` | build a list, then add up its items by index | index *i* follows *i* links: O(*n*²) |

Each prints the length and a checksum, so you can see that the work was really done. Here is what happened on my machine (an AMD Ryzen 5 4600H under WSL 2), the best of three runs, with `make N=20000` and then `make N=40000`:

| | N = 20,000 | N = 40,000 |
|---|---|---|
| array, insert at the front | 0.26 s | 1.08 s |
| list, insert at the front | under 0.01 s | under 0.01 s |
| array, add up by index | under 0.01 s | under 0.01 s |
| list, add up by index | 0.20 s | 0.81 s |

Two things to notice. First, the two slow cases are slow in the *same way*: doubling *N* made each about **four times** slower (0.26 → 1.08 and 0.20 → 0.81), which is what O(*n*²) predicts (Chapter 13). Second, the pattern is a mirror image. The array is hopeless at inserting at the front and instant at reaching item *i*; the list is the reverse. Neither is "better". They answer different questions, so the question to ask first is *what will my program do most often?*

Two honest caveats. The list's cost is not only the links: following *i* links means reading *i* different places in memory, and modern CPUs are much faster at reading memory that is side by side (they fetch it in advance), so lists are often slower in practice than their step counts suggest. And an array of *n* items needs only the items; a list also stores one 8-byte pointer per item, so my 4-byte numbers take 16 bytes each in a node, four times as much. Which is why, when you can, you choose the dynamic array first. Chapter 16 measures this effect directly (memory is fetched in 64-byte lines) and shows how to lay data out for it.

## 15.7 OSE milestone: Checkpoint D

Directory: [`projects/ose-character-manager/ch15-collection/`](../../projects/ose-character-manager/ch15-collection/)

The party is now a **vec of 52-byte character records**, and the program gains three things:

- **9) Choose the current character.** Options 1 to 5 (show, edit, roll) work on the *current* character instead of always the first. The program remembers the current character by its **index**, not by its address, which is the rule of §15.4: adding a character may move the storage.
- **r) Remove a character by name.** The name is searched with Chapter 13's linear search, and the match is removed with `vec_remove`. Later characters slide down one place, and the current-character index is adjusted: removing someone *before* the current character lowers the index by one so it still names the same person; removing the current character leaves the index alone, so the mark moves to whoever slid into that place (in the session below, removing Pip while Pip was current made Zenobar current); and if the current character was the last one, the new last becomes current.
- **u) Undo the last removal.** Each removal first pushes a copy of the character onto a **second vec used as a stack** (`vec_push` and `vec_pop` only). Undo pops it, puts it back where it was with `vec_insert` (which is why each undo entry is the 52-byte record followed by the 4-byte index it came from, 56 bytes), and makes the restored character the current one.

```console
$ printf '9\n2\n1\nr\nPip Underbough\n8\nu\n8\nq\n' | ./character
```

<!-- expect: printf '9\n2\n1\nr\nPip Underbough\n8\nu\n8\nq\n' | ../../projects/ose-character-manager/ch15-collection/character => The party now has 3 characters. -->
<!-- expect: ls ../../projects/ose-character-manager/ch15-collection/tests/*.in | wc -l => 25 -->That session makes Isolde Verrane current, shows her sheet, removes Pip Underbough ("The party now has 3 characters."), lists the party, undoes the removal, and lists it again with Pip back in third place. Removing two characters and then undoing twice restores them last-removed-first, as a stack must: I removed Pip and then Isolde, and the two undos brought back Isolde first, then Pip, each in her or his original place.

**Tests.** `make test` runs 25 input/expected-output tests (`add-grows`, `remove-edge`, `remove-undo`, `undo-after-change`, `choose-current`, and the earlier ones) and **8 random-session tests**: for each seed, `fuzz_party.py` generates 400 random commands (add, remove, undo, choose) together with the party a Python model says should result, and the program's party listing must equal the model's. With the dice sanity check, 33 checks pass.

One more decision worth reading in the source: an undo entry is a *copy* of the character, not a pointer to it, so later edits to the party cannot disturb it (the test `undo-after-change` covers this). That follows directly from the vec rule: copy in, copy out, never hold an address across a change.

## 15.8 Guided exercises

1. **A fourth pair.** Teach `brackets.asm` about `< >`. Which parts of the program change? (Test `<([])>` and `<(>)`.)
2. **How many slots?** In `ring.asm`, change `SLOTS` to 16, then to 4, and run the tests (the model in `model_ring.py` has the capacity 8 in one place; change it to match). Both work. Now write down, for `SLOTS = 8` and `SLOTS = 6`, the value of `SLOTS - 1` in binary and which slot numbers `AND` can possibly produce. Predict what a six-slot ring would do wrong, then check with §15.10.
3. **Faster moves.** In `vec_insert`, the backward copy moves one byte at a time (`rep movsb`). If the element size is a multiple of four, `rep movsd` can move four bytes per step. Make that change in a copy of the library and run `vec_test`. When would it be wrong? (A one-byte vec is the example to think about.)
4. **Growing the list.** Add a command `c` to `lists.asm` that prints how many nodes the list has. Do you walk the list each time, or keep a counter? What does each choice cost on `f`, `b`, and `r`?

## 15.9 Independent challenge

**A postfix calculator.** In *postfix* (reverse Polish) notation the operator follows its operands: `3 4 +` is 7, and `3 4 + 2 *` is (3 + 4) × 2 = 14. No parentheses and no precedence rules are needed, because the order of the tokens says everything. Read a line of space-separated tokens. A number is pushed on a stack; `+`, `-`, and `*` pop two numbers (call the top one *b* and the one below it *a*), compute *a* OP *b*, and push the result. At the end exactly one value must remain: print it. Report these errors, each stopping the line: stack underflow (an operator with fewer than two numbers), a bad token, a negative result, an overflow past 4294967295, an empty expression, and too many values left over. Use Chapter 10's `parse_uint` for the numbers and a `vec` for the stack. Check your program against an independent model written in Python on random input.

## 15.10 Broken program

[`debugging/broken/15-ring-six/`](../../debugging/broken/15-ring-six/) is `ring.asm` with six slots instead of eight, and nothing else changed. It builds and runs without complaint. Feed it `e 1` to `e 6` and print the queue, then dequeue two and enqueue two more. The printed queue is not what you put in. Use the debugger to watch which slots the enqueues write to, write down the sequence of slot numbers, and write the root-cause explanation. Do not look at the solution first; the clue is Section 15.3 and your answer to Exercise 2.

## 15.11 Documentation exercise

1. Linux's C library ships a set of macros for exactly the structures in this chapter. Read `man 7 queue`: what five list and queue types does it describe, and which of them is a singly linked list like ours? What does it say about choosing between them? (It uses the phrase "LIFO queue" for one use of a singly linked list; which structure of this chapter is that?)
2. `man 3 insque` describes `insque` and `remque`, library functions that insert into and remove from a doubly linked list. What must the first two fields of your node be for them to work? (Compare our node, whose first field is `next` and second is `value`.)
3. In the Intel SDM, find the entry for `AND`. Which flags does it set? After `and eax, offset SLOTS - 1` in `enqueue`, is the zero flag meaningful? Is the carry flag?

## 15.12 Summary

- A data structure is defined by its **operations**, and judged by what they cost. The same operations can sit on different storage.
- A **stack** is last in, first out: push and pop at one end. Bracket matching, function calls, and undo are all "most recent first".
- A **queue** is first in, first out. A **ring buffer** makes it O(1) without moving items: keep `head` and `count`, and wrap indexes with `AND (SLOTS - 1)`, which needs `SLOTS` to be a power of two.
- A **dynamic array** (`vec`) gives O(1) access by index and O(1) append on average, but O(*n*) insertion or removal elsewhere. Elements are copied; keep an **index**, not an address, across any call that can grow or shrink it.
- A **linked list** gives O(1) insertion and removal at a known place and reversal without copying, but O(*n*) to reach the *n*-th item, and costs one pointer per item. Nodes from a **pool** with a **free list** avoid a system call per node.
- Measure before you decide: here, doubling *N* made the quadratic cases four times slower, and the array and the list were each fast exactly where the other was slow.
- Checkpoint D: the OSE party has a current character (by index), removal by name, and an undo stack, with 33 passing checks.
- There are more structures to come. Chapter 17 builds the hash table (map and set), Chapter 18 trees and heaps, Chapter 19 allocators, Chapter 20 sorting and bitsets; Chapter 16 first asks how the data should be laid out.

## 15.13 Transfer

*Checked:* the code and results below come from the `ch15` files in [`reference/language-checks/`](../../../reference/language-checks/) (rerun with `make ch15`); tested with GCC 15.2, rustc 1.99.1, Zig 0.17.0, Python 3.14.4. Timings are from a single run and vary from run to run; the ratios are what matter.

**C** has no list type in the language, but the C library on Linux ships the BSD `<sys/queue.h>` macros (the ones from `man 7 queue`). They are **intrusive**: the link is a *field of your own struct*, not a separate node. With `STAILQ_ENTRY(item) link` inside `struct item`, the program printed `10 20 30` for three inserted items and `sizeof(struct item) = 16`: the 4-byte value, padding, and an 8-byte link, the same 16 bytes as our node.

**Rust** provides all three in the standard library, with different storage behind them. Inserting 20,000 numbers at the front took `Vec::insert(0, …)` **10.5 ms**, `VecDeque::push_front` **171 µs**, and `LinkedList::push_front` **861 µs**. `VecDeque` is a ring buffer, the structure of §15.3, which is why it beats the plain `Vec` by about 60 times here, and also beats the `LinkedList`, because contiguous memory is fast (the caveat of §15.6, measured). Printing a `VecDeque` that had wrapped around showed it as two slices: `([3, 4, 5, 6, 7, 8], [9])`, one slice up to the end of the buffer and one after the wrap.

**Zig** makes the storage explicit. An `ArrayList(u32)` used as a stack pushed 1, 2, 3 and popped `3 2 1`. Its `DoublyLinkedList` is intrusive like C's: the node is a field inside your struct, and nothing is allocated for the nodes (`node size 16 bytes`, for two 8-byte pointers). Prepending two items and appending a third printed them in the order `20 10 30`.

**Python** has one list type, which is a dynamic array, so `list.pop(0)` on 100,000 items took **0.638 s** while `collections.deque.popleft()`, a double-ended queue, took **0.004 s**; inserting 20,000 items at the front took 0.041 s for `list.insert(0, x)` and 0.001 s for `deque.appendleft(x)`. The pattern is yours from §15.6: the plain list is an array and is slow at the front; the deque is built for it. As a stack, `list.append` and `list.pop` are the O(1) operations, and `append(1)`, `append(2)`, `append(3)` then three pops gave `3 2 1`.

The pattern across languages: whatever it is called, a structure is a set of operations with costs, backed by contiguous storage or by links. Languages differ in whether they give you the structure (Rust, Python), the parts (C's macros, Zig's intrusive nodes), or nothing (assembly). Choosing well means asking which operation your program does most.

**OSE milestone:** the party is a `vec` of character records with a current character (an index), removal by name, and an undo stack; 25 file tests and 8 random sessions against a Python model pass, and no code keeps a character's address across a call that can move the storage.
