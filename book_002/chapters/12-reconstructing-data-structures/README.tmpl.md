# Chapter 12 — Reconstructing Data Structures

<!-- diagrams: 6 -->

**Prerequisites:** Book 2, Chapters 4 to 7 (reading disassembly, Ghidra, what compilers do) and, from Book 1, the structures you built yourself: [records](../../../book_001/chapters/12-records/README.md) (Chapter 12), [stack, queue, array and list](../../../book_001/chapters/15-data-structures/README.md) (15), [columns](../../../book_001/chapters/16-data-oriented-design/README.md) (16), [hash tables](../../../book_001/chapters/17-hash-tables/README.md) (17), [trees](../../../book_001/chapters/18-trees-and-heaps/README.md) (18) and [allocators](../../../book_001/chapters/19-allocators/README.md) (19).

**By the end of this chapter you can:**
- Say what a compiled function tells you about a structure's layout: field offsets, sizes, element strides, padding, and what it does **not** tell you.
- Recognize an array, a record, a linked list, a tree, a hash table, a growable array, a ring buffer, a tagged union and a C++ object from the way code reaches memory.
- Use allocation sizes, strides and constants as evidence, and write down how sure you are.
- Define a structure in Ghidra, apply it to a function, and see the decompiler's output become readable.
- Check a recovered layout against the program (gdb) and against the source (gdb's `ptype /o` on the symbol build).

In Book 1 you wrote `struct item { ... }` and the compiler turned every `v[i].price` into an address. A compiled program has no `struct`. It has *addresses*: a base in a register, a number added to it, a width. This chapter is about going the other way: from "load 8 bytes at `rdi+0x18`" back to "the `price` field of an item".

## 12.1 Evidence, not declarations

A data structure in a binary is not written down anywhere. It is **implied** by habits that repeat across the code:

```text
   what the code does                             what you can conclude                    how sure
   ---------------------------------------------  ---------------------------------------  ----------
   mov  eax, [rdi+0x18]  (width 4, offset 0x18)   "there is a 4-byte thing at +0x18"       certain
   loop: add rdi, 0x20 ... cmp rdi, rdx           "elements are 32 bytes apart"            certain
   the same base+0x18 read in 5 functions         "a field, used by many"                  very likely
   malloc(0x28) then writes at +0, +8, +0x10 ...  "the structure is 40 bytes"              likely
   bytes +4 and +5 never touched anywhere         "padding... or a field nobody reads"      unknown
   the field named in a string / log message      "its name" (only a guess at the name)    a guess
```

Every row is an **observation** (what the instructions say) or an **inference** (what the author probably meant). A good reconstruction keeps the two apart: the offsets and widths are facts about this binary; the names, and the idea that a field is "the price", are hypotheses. Chapter 1's loop (observe, hypothesize, predict, test, document) is the method; this chapter fills in what to look at.

One more thing to carry into everything below. The compiler is allowed to read fewer bytes than the structure has. A function that only sums prices touches one field of a 32-byte record. To learn the other fields, read the *other* functions: the one that creates the record, the one that prints it, the one that frees it.

## 12.2 The lab

Every structure of this chapter is one you built in Book 1. The lab program, `samples/lab.c`, has one function for each, and every function is `noinline` so that it stays a separate thing to read. You are given only the stripped build; the source and the symbol build are the **answer key**, to be opened when you have a hypothesis to check.

```console
$ make
```

{{run: out/lab}}

The program prints one line for each structure. The stripped binary has no names; Ghidra's analysis finds the functions anyway (Chapter 6). The lab's own twelve functions are the `FUN_` lines from `0x401180` on, in address order (the three below `0x401180` are the PLT header and C start-up code); the C library's functions are named from the dynamic symbol table, and `main` is not among them (Chapter 4 showed how to recognize it: it is the function `_start` hands to `__libc_start_main`).

{{run: ../../tools/ghidra.sh out/lab functions | grep FUN_}}

`show.sh` prints a range of the disassembly without the noise (address, then the instruction; no raw bytes); `key.sh` runs gdb's `ptype /o` on the symbol build, the true layout of a type. Both are in the chapter directory.

## 12.3 Arrays: strides and scales

An array is the easiest thing to see, because the *distance between elements* is in the code. There are two usual shapes. Here is a function from the lab at `0x401180` (the first of the `FUN_` list):

{{run: ./show.sh out/lab 0x401180 0x4011c9}}

Read it as a loop. `rax` starts at the base `rdi` and ends when it equals `rdi` plus `n << 5`: that is, the end pointer is the base plus `n * 32`. `rax` advances by `0x20` each pass. So the elements are **32 bytes** apart. Inside one element the loop reads a 2-byte value at `+6` (`movzx edx, WORD PTR [rax+0x6]`, converted to a double) and an 8-byte double at `+0x18`. It multiplies them and adds the product to a running total. Nothing here says these belong to a *record*, but 32 is not the size of anything it reads: the elements are bigger than the pieces the loop touches. That gap is the first sign of a record.

The second shape is the same sum over two *separate* arrays, `FUN_004011c9`:

{{run: ./show.sh out/lab 0x4011c9 0x401209}}

Now there is no pointer that moves by a record size. The index `rax` counts 0, 1, 2, ..., and every access *scales* it: `[rsi+rax*2]` reads a 2-byte value from one array, `[rdi+rax*8]` an 8-byte value from another. The **scale factor is the element size**: 2 and 8. This is the structure-of-arrays layout of [Book 1, Chapter 16](../../../book_001/chapters/16-data-oriented-design/README.md): two columns, one for each field the loop uses.

```text
   array of structures (the first function)               structure of arrays (the second)

   v -> +--------+--------+--------+--------+            qty   -> | q0 | q1 | q2 | q3 |      2 bytes apart
        | rec 0  | rec 1  | rec 2  | rec 3  |            price -> | p0       | p1       | ...  8 bytes apart
        +--------+--------+--------+--------+
        <-0x20--><-0x20-->                                loop:  qty[i]   =  [rsi + i*2]
                                                                 price[i] =  [rdi + i*8]
   loop:  add rax, 0x20   (one pointer, big step)
          fields at [rax+6] and [rax+0x18]               one base register PER FIELD, one index
```

Three habits tell you which layout you are looking at. One register that moves by a constant and is dereferenced with small fixed offsets: an array of structures. One index register, used with scale 1, 2, 4 or 8 against several different bases: columns. A single base with the index scaled *and* a displacement (`[rax+rcx*8+0x10]`): an array whose elements are bigger than the scale, so the compiler had to multiply the index by the stride first (`imul`, or `shl`, or `lea`) and add a displacement for the field. Chapter 7 listed the multiplication tricks.

> **Look it up.** The scale in an x86-64 address can only be 1, 2, 4 or 8, so a 32-byte element needs a shift (`shl rsi, 5`, as the end-pointer computation above uses) or an `imul`. The Intel SDM, Volume 1, chapter 3, section "Specifying an Offset", describes the base + index*scale + displacement form (I cite it by title, not by section number, which I did not check).

## 12.4 Records: offsets, sizes, padding

A record is **the set of offsets that one base pointer is used with**. Collect every `[reg+constant]` that uses the same base across all the functions you can find; the constants are the field offsets, and the widths of the instructions (`BYTE`, `WORD`, `DWORD`, `QWORD`) are the field sizes. Here is the true answer for the lab's record, from the symbol build:

{{run: ./key.sh 'struct item'}}

Compare it with what the loop in §12.3 revealed: a 2-byte field at 6 (`qty`) and an 8-byte one at `0x18` (`price`) in a 32-byte element. Everything else is *invisible to that function*: the 4-byte `id` at 0, the 1-byte `kind` at 4, the 12-byte `name` at 8. The holes are padding the compiler put in for alignment: a 2-byte field must start at an even offset, so there is a byte of padding at 5; a double must start at a multiple of 8, so 4 bytes of padding follow the name. [Book 1, Chapter 12](../../../book_001/chapters/12-records/README.md) derived these rules by hand; here you apply them backwards. If you know the fields and their sizes, the layout is forced. If you see a double at `0x18` and a word at 6, the space between 8 and `0x18` is at least 16 bytes of *something*, and `main`, which fills in the first record, tells you what:

{{run: ./show.sh out/lab 0x40144b 0x4014aa}}

`main` writes a dword `1` at `rsp+0xe0` (the id of the first record), a byte `7` at `+0xe4` (`kind`), a word `3` at `+0xe6` (`qty`, matching the `+6` the loop read), and a quad word at `+0xe8` that is `0x746c6f62`: the ASCII bytes `b`, `o`, `l`, `t` in little-endian order (Book 1, Chapter 3). Four functions' worth of evidence assemble into the layout:

```text
   offset   0         4    5    6         8                       0x14        0x18               0x20
            +---------+----+----+---------+-----------------------+-----------+------------------+
            |   id    |kind|pad | qty     |  name (12 bytes)      |  padding  |  price (double)  |
            +---------+----+----+---------+-----------------------+-----------+------------------+
   seen by:  main       main      main+loop  main (the string)                    main+loop
             (dword 1)  (byte 7)  (word, +6)  (bytes "bolt")                      (QWORD at +0x18)
   size 32: the stride of the loop, and 8 + ... rounded up to the alignment of the double (8)
```

The **size** of a record comes from three places, in decreasing order of reliability: the stride of a loop over an array of them (here `0x20`); the size passed to the allocator when one is created (§12.11); and the arithmetic of the last field's end rounded up to the alignment of the largest field.

## 12.5 Linked lists

A linked list node has a **pointer to its own kind**. In code that is a loop whose induction variable is not an index but a pointer, and whose step is a *load from the pointer itself*:

{{run: ./show.sh out/lab 0x40122b 0x401256}}

`rdi` is the current node. The loop adds a 4-byte value read at `[rdi]` (`movsxd rdx, DWORD PTR [rdi]`) to the total, then replaces `rdi` with the 8-byte value at `[rdi+8]`, and stops when that is zero. The shape (`p = [p+8]; test; jne`) is the whole signature: **the node has a pointer at +8, and a null terminates the chain**. The function that builds the list is the other half:

{{run: ./show.sh out/lab 0x401209 0x40122b}}

`malloc(16)` (`mov edi, 0x10`; the allocation is the node's size), a 4-byte store at `+0` (the value), an 8-byte store at `+8` (the old head), and the new node is returned. A new node points at the *old head*: items are pushed on the front, and the last one pushed is the first one the walk sees (Book 1, Chapter 15's `list_push`).

The same pattern at a larger scale: curl's `curl_slist`, a list of strings (the `-H` headers of a request are one). <!-- expect: nm out/curl-sym | grep ' curl_slist_append$' => 4b8d0 -->
In the stripped build, the function at `0x14b8d0` (Ghidra's address; the file's is `0x4b8d0`) has this raw decompilation, saved before any types were applied:

{{run: cat out/curl-before-slist.txt}}

Read it as you read `list_sum`. `strdup` (the library call, through a function pointer: curl lets applications replace the allocator) then `malloc(0x10)`: a 16-byte node. The node's first word is the string and its second (`plVar3[1] = 0`) is the next pointer, set to null. If the list is not empty the code walks `plVar1 = plVar4[1]` to the tail and links the new node there: **append at the end**, which is O(n) and is why this list never grows long. That is enough to write the type, and to find out what the function is called: the symbol build says `curl_slist_append`, and `include/curl/curl.h` declares `struct curl_slist { char *data; struct curl_slist *next; }`. Here are the facts of §12.12 applied:

{{run: GH_PROJECT=$PWD/ghidra-curl ./gh.sh run curl ReDecompile 0x14b8d0}}

## 12.6 Trees

A tree node has *two* pointers to its own kind. The code is usually **recursive** (the function calls itself with `[rdi+8]` and `[rdi+0x10]`) or a loop that picks one of the two:

{{run: ./show.sh out/lab 0x401256 0x4012a6}}

Read the comparisons and the call targets. `cmp DWORD PTR [rdi], esi` compares the node's 4-byte field at `+0` with the argument; one side recurses with `[rdi+8]` and stores the result back at `[rbx+8]`, the other with `[rdi+0x10]` and stores at `[rbx+0x10]`. A null pointer is where a new node is made: `calloc(1, 0x18)`, a **24-byte** node (`key` at 0 and two pointers, 4 bytes of padding between, `0x18 = 4 + 4 + 8 + 8`), and the key is stored at its `+0`. The smaller key goes one way and the other goes the other: this is a **binary search tree**, and from the code alone you can say that the left child is at `+8` and the right at `+0x10` *only if* you accept that "smaller goes left" is the convention; the binary only says "`jle` takes the `+0x10` branch".

The next function is what a tree walk looks like without the comparison. Two recursive calls, one each way, and a maximum:

{{run: ./show.sh out/lab 0x4012a6 0x4012dd}}

`tree_depth` returns `1 + max(depth(left), depth(right))` (Book 1, Chapter 18). If you see two pointers, one `max`-like step and `1 +`, you are looking at a measure of height. Recursion in compiled code is not hidden: the function contains a `call` to **its own address**.

## 12.7 Hash tables

A hash table has an **array of buckets** (a pointer, and a size or a mask), a **hash function** applied to the key, a reduction of the hash to a bucket number (a mask for a power of two, or a remainder), and a **chain** walk (or a probe loop) with a key comparison:

{{run: ./show.sh out/lab 0x40132a 0x40134e}}

The first two instructions are the hash and the reduction: `imul eax, esi, 0x9e3779b1` multiplies the key by a constant, and `and eax, DWORD PTR [rdi+8]` keeps the low bits given by a mask stored in the table. **`0x9e3779b1`** is worth remembering: it is the 32-bit golden-ratio constant of *Fibonacci hashing* (Knuth, *The Art of Computer Programming*, volume 3), a constant you will see again and again. Then `[rdi]` is the bucket array (a pointer), the bucket is `[rdx+rax*8]` (a scale of 8: an array of pointers), and the loop walks `e = [e]` while `[e+8]` (the entry's key, 4 bytes) is not the one wanted. So: a table of `{buckets pointer, mask, ...}`, entries of `{next pointer at 0, key at 8, ...}`.

Even a constant that you do not recognize is evidence: a multiplication by a large odd number and a mask is a hash function and a power-of-two table, whatever it is called.

Curl's own hash table is the same shape with the pieces made *replaceable*. This is `Curl_hash_pick` (the function that looks a key up) in the stripped build, before types:

{{run: cat out/curl-before-hash.txt}}

The table lookup is `*param_1`, the bucket array (offset 0 of the table); `param_1[2]`, the bucket *count*, is passed to the hash function; the bucket for the key is `*(bucket_array + hash*8)` and the chain is walked with `plVar5 = *plVar5` (next at offset 0). Two things are new. The **hash function and the comparison are called through a table**, `(&PTR_LAB_001bc440)[type * 2]` and `[type * 2 + 1]`: `type` is a byte at `param_1 + 0x20`, and the table has an entry (a pair of function pointers) per kind of key. That is a **tagged dispatch**: a small integer chooses which functions to use (§13.7 returns to it). And the element's key is not a pointer but is stored *inline*, at `plVar5 + 4`: the **key follows the header in the same allocation**. The insertion function confirms it with an allocation size (§12.11).

## 12.8 Growable arrays and ring buffers

A **growable array** is three words: a data pointer, a length and a capacity. Its signature is a comparison of two of them, then a doubling, then a `realloc`:

{{run: ./show.sh out/lab 0x40134e 0x40139c}}

`[rdi+8]` (the length) is compared with `[rdi+0xc]` (the capacity); when they are equal the capacity becomes `eax + eax` (doubled) or 4 if it was zero (the `cmove`), and the data pointer `[rdi]` is replaced by `realloc(old, new_capacity << 2)`, **4 bytes per element**. After that, the element is stored at `[data + len*4]` and the length is incremented. That is the whole `vec` of [Book 1, Chapter 15](../../../book_001/chapters/15-data-structures/README.md): `{int *data; uint32 len; uint32 cap}`, 16 bytes with `len` at 8 and `cap` at `0xc`.

A **ring buffer** has a fixed array inside the structure, a head and a count, and a *mask* instead of a division:

{{run: ./show.sh out/lab 0x40139c 0x4013c3}}

`and edx, 7` reduces `head + count` to a position: 8 slots (a power of two, so the mask is one less); `cmp eax, 8` is the capacity test; the byte is stored at `[rdi+rdx]`, **inside the structure** (no pointer is loaded first), so the 8-byte buffer is at offset 0, and `head` and `count` follow at 8 and `0xc`. A fixed buffer and an `and` with a small constant: a ring.

## 12.9 Unions and tagged unions

When several fields share an offset, you are looking at a **union**, and when something chooses between them, a **tagged union**. The giveaway is a *switch on a field at the start of the structure*, with each branch reading the following bytes **differently**:

{{run: ./show.sh out/lab 0x4013ec 0x40144b}}

`cmp eax, 2`, `cmp eax, 3`, `cmp eax, 1`: the field at `+0` takes the values 1, 2 and 3: the **tag**. The arm for tag 1 reads one double at `+8`; the arm for 2 reads two doubles, at `+8` and `+0x10`; the arm for 3 reads four ints at `+8`, `+0xc`, `+0x10`, `+0x14`. The bytes from `+8` are a double in one branch and an int in another: they are the **same bytes seen through different types**, and the tag says which view is valid. Do not recover this as one struct with seven fields; that would pretend that all seven exist at the same time. The layout:

```text
   offset   0       4       8                       16                      24
            +-------+-------+-----------------------+-----------------------+
   tag 1    | tag=1 | (pad) | r : double            |                       |   circle
            +-------+-------+-----------------------+-----------------------+
   tag 2    | tag=2 | (pad) | w : double            | h : double            |   rect
            +-------+-------+-----------------------+-----------------------+
   tag 3    | tag=3 | (pad) | x0 : int  | y0 : int  | x1 : int  | y1 : int  |   segment
            +-------+-------+-----------------------+-----------------------+
   the union is the part from offset 8: as big as its biggest arm (16), aligned to its strictest (8);
   the whole record is 24 bytes
```

The true layout, from the symbol build, with the union nested the way the source wrote it:

{{run: ./key.sh 'struct shape' | grep -E 'int tag;|union \{|\} u;|bytes\):   24'}}

## 12.10 Objects: vtables and RTTI

C++ virtual functions give an object a hidden first field, the **vtable pointer**, and every virtual call goes *through* it. The lab's C++ sample, `samples/animals.cpp`, has a base class and two derived ones. This is the function that totals legs over an array of base-class pointers, with its virtual call:

{{run: ./show.sh out/animals 0x401176 0x4011e6}}

The first `mov rax, QWORD PTR [rax]` fetches the array element (the object pointer); the second loads the object's first 8 bytes: the **vtable pointer**. Then `add rax, 0x18` and `mov rdx, QWORD PTR [rax]` load a function pointer from the vtable and `call rdx` calls it with the object (`this`) in `rdi`. The fixed offset `0x18` is the function's **slot** (slot 3, times 8) counted from the address the vtable pointer holds. Many different classes share this call; each has its own vtable. A constructor shows where they come from: `Dog`'s constructor (at `0x401452`) stores the constant `0x402060` into the new object's first word, after calling the base-class constructor. The vtables themselves are in read-only data; gdb can read them without any symbol, once you know the address (the constructors give it):

{{run: gdb -batch -iex "set debuginfod enabled off" -ex 'x/6a 0x402050' -ex 'x/6a 0x402020' out/animals 2>&1}}

The first (at `0x402050`) is the vtable of `Dog`, the second (`0x402020`) of `Bird`. Each is **six** words: the *offset to top* (0, for single inheritance), a pointer to a **type information** object (`0x4020d0` and `0x4020b0`), and then four function pointers: the two destructors (complete-object and deleting), `name()`, and `legs()`. The constructor's constant, `0x402060`, is the address of the *third* word: the vtable pointer in an object points *past* the two header words, which is why the virtual call's offsets start at 0 for the first function and why `legs()` is at `+0x18`. The only difference between the two tables is the slots of the functions the classes override: `Bird` has its own `name` (`0x4014ce`) and its own `legs` (`0x4014de`), while `Dog` points its `legs` slot at `0x401442`, the base class's `legs`. The layout of the objects themselves is simple: the vtable pointer at 0, then `Animal`'s own field (`age`, at 8), then the derived class's fields (a `Bird`'s `wingspan` at `0xc`).

The type information is **run-time type information** (RTTI), and it survives stripping because exceptions and `dynamic_cast` need it. Its second word points at the mangled *name* of the class:

{{run: gdb -batch -iex "set debuginfod enabled off" -ex 'x/3a 0x4020d0' -ex 'x/s 0x4020e8' -ex 'x/3a 0x4020b0' -ex 'x/s 0x4020c8' out/animals 2>&1}}

The `Dog` type information is three words: a pointer into the C++ runtime's vtable for *single-inheritance class information* (`__si_class_type_info`, a class with exactly one base), the name pointer (`0x4020e8`, the string `3Dog`: a length and the name, from the C++ name-mangling scheme), and a **pointer to the type information of the base class** (`0x4020f0`, `Animal`'s). So a stripped C++ binary tells you its class hierarchy and every class's name: `strings` finds `4Bird`, `3Dog` and `6Animal`, and following the third word of each gives the edges. That is a gift. (A program compiled with `-fno-rtti` withholds it.)

> **Look it up.** The layout of vtables and type information is specified by the *Itanium C++ ABI*, used by GCC and Clang on Linux (it is the C++ counterpart of the System V ABI of Chapter 4). It is published at `itanium-cxx-abi.github.io/cxx-abi/abi.html`. I did not fetch it in this session: I know its sections on the virtual table layout and on RTTI layout by name from memory, so check them against the text. The numeric layout above is what the running binary showed.

## 12.11 Allocation sites reveal sizes

The size passed to `malloc`, `calloc` or `realloc` is the **size of the thing being created**. It is the most reliable size evidence there is, because it is not an inference: the programmer asked for exactly that many bytes. `ltrace` prints every library call a dynamically linked program makes. Here are all the allocations of the lab, with the pointers removed and runs collapsed:

{{run: ltrace -e malloc+calloc+realloc out/lab 2>&1 >/dev/null | sed -E 's/^lab->//; s/ *= .*//; s/0x[0-9a-f]+/PTR/' | grep -v exited | uniq -c}}

Match each line to a structure. Four `malloc(16)`: list nodes. Eight `calloc(1, 24)`: tree nodes. One `calloc(8, 8)`: eight bucket pointers (the table's bucket array). Ten `malloc(16)`: hash entries. And a single `realloc` that starts at `(nil, 16)` and is then asked for 32 and 64 bytes: a growable array of 4-byte ints going from 4 to 8 to 16 elements. The two kinds of 16 look the same in the trace; the *code* around each call tells you which is which (a `value, next` pair, or a `next, key, value` triple).

<!-- expect: cat out/curl-before-add.txt => + 0x28) -->
When the size is not a constant, the arithmetic is the evidence. In curl's `hash_add` the allocation is `malloc(key_length + 0x28)`: a **40-byte header plus the key's bytes**, because the key is stored inline at the end of the element. That is a *flexible array member*, and you will see it whenever the size of an allocation is a constant plus a variable.

## 12.12 Types in Ghidra

Everything so far has been done in your head. The decompiler can do the bookkeeping, if you give it types. The raw decompilation of the array-of-records function has the same shape as the assembly, with arithmetic on a plain integer:

{{run: ./gh.sh run lab ReDecompile 0x401180}}

Now record what we concluded as a **structure** in the program's data type manager and apply it to the function's parameter (the scripts are the ones of Chapter 6 plus `ReStruct2.java` of this chapter, which also knows about doubles, pointers and unions):

```console
$ ./gh.sh run lab-found ReStruct2 item_t 32 "0:uint:id:1 4:uchar:kind:1 6:ushort:qty:1 8:char:name:12 24:double:price:1"
$ ./gh.sh run lab-found ReSignature 0x401180 "double total_value(item_t * v, int n)"
```

and look again, in the copy of the program where `findings.sh` has applied all of this chapter's conclusions:

{{run: ./gh.sh run lab-found ReDecompile 0x401180}}

`v->price`, `v->qty` and `v = v + 1` (a pointer to a 32-byte thing, advanced by one) replace the raw arithmetic, because the decompiler now knows the layout. A list node, whose pointer refers to its own type, and the tagged union, are shown the same way:

{{run: ./gh.sh run lab-found ReDecompile 0x40122b}}

{{run: ./gh.sh run lab-found ReDecompile 0x4013ec}}

The whole investigation is `findings.sh`, one line for each structure and each function. Here is its beginning:

{{listing: findings.sh:1-12}}

Two cautions. **A type is a hypothesis you have made executable.** If you apply a wrong layout the decompiler will happily produce confident, readable, wrong code (Chapter 6's warning). A *union* is a first-class idea in Ghidra's data type manager: `ReStruct2 shape_u union ...` defines one, and `shape_t` embeds it at offset 8, so the decompiled `shape_measure` writes `(s->u).rect.w` and `(s->u).segment.x1`. Notice what it *cannot* do: where several arms overlap, Ghidra picks one name for the access (the circle's radius, a double at `+8`, is printed as `rect.w`, the first arm with a double there). The union tells the decompiler which layouts exist, not which tag is current; the tag test in the code is still yours to read.

## 12.13 Putting it together: curl's hash table

A real structure, recovered the way you would recover your own program's. The functions are `hash_pick` (look a key up, §12.7) and `hash_add`. The structures were derived from three observations. The **table header** is used as `param_1[0]` (the bucket array), `param_1[2]` (a count that is passed to the hash function: the number of slots), `param_1[3]` (incremented when an element is added: the number of elements) and a byte at `param_1 + 0x20` (the *type* that chooses the functions). The **element** is `next` at 0, a value at 8, a destructor-like function at `0x10` (stored by `hash_add` from its fifth argument), the key length at `0x18`, and the key *inline* at `0x20`; its allocation is `key_len + 0x28`. These are `helem_t` and `hash_t` in `curl-findings.sh`:

{{listing: curl-findings.sh:9-14}}

and the result of applying them is a function that reads like the source:

{{run: GH_PROJECT=$PWD/ghidra-curl ./gh.sh run curl ReDecompile 0x12eb00}}

The answer key, for the symbol build of the same curl, is the true layout of `struct Curl_hash` and of one element:

{{run: ./key.sh 'struct Curl_hash' out/curl-sym | head -9}}

{{run: ./key.sh 'struct Curl_hash_element' out/curl-sym | head -8}}

The recovered layouts agree, offset for offset: table at 0, dtor at 8, slots at `0x10`, size at `0x18`, type at `0x20`; element next at 0, ptr at 8, dtor at `0x10`, key length at `0x18`, key at `0x20`. Notice what the reconstruction **did not** find out: the *names* (`Curl_hash`, `Curl_hash_element`: we called them `hash_t` and `helem_t`), the type of the type field (an enumeration), and that the `type` byte is followed by seven bytes of padding. You can recover the shape of a structure and the facts about its use, never its author's vocabulary.

## 12.14 How sure are you? Check the layout

An inferred layout is a prediction, and predictions can be tested. Two ways.

**Against the running program.** gdb can stop in a function and show you real memory. Break in the list walk, and look at the node in `rdi`: if the layout is `{int value; ptr next}`, the 4-byte value should be one of the pushed numbers and the word at `+8` should be a pointer or zero:

{{run: gdb -batch -iex "set debuginfod enabled off" -ex 'break *0x40122b' -ex run -ex 'p *(int *)$rdi' -ex 'p *(long *)($rdi + 8) != 0' -ex 'p *(int *)*(long *)($rdi + 8)' out/lab 2>&1 | grep '^\$'}}

The first node (the last one pushed: 40) has a non-null next, and the next node holds 30: the list is walked from the front, as `list_push` built it. The prediction could have failed (the second number could have been garbage), and that is the point.

**Against the source**, when you have it: the answer key of this chapter. `key.sh` on a symbol build, and (for a program that has debugging information) `ptype /o` is the check you cannot argue with. For a stripped binary you can have neither, which is why the *confidence* column of §12.1 matters: write which offsets you saw, in how many functions, and which you inferred.

> **A note on what was not tested.** Everything in this chapter was run on x86-64 Linux with GCC 15.2.0, g++ 15.2.0 and Ghidra 12.2. Optimizing compilers are allowed to change a structure's use (split it into registers, keep only a field, vectorize a loop), so a layout recovered from `-O2` code is a layout *as the code uses it*, not necessarily as the programmer wrote it. Windows and C++ programs built with MSVC use different vtable and RTTI layouts; this chapter did not check them.

## 12.15 Guided exercises

The solutions are in [`book_002/exercises/solutions/ch12/`](../../exercises/solutions/ch12/) (spoilers).

1. **The fields nobody reads.** `total_value` touches only `qty` and `price`. Use `main` (`0x40144b`) to find the offset, width and value of the *other* three fields of the first record. (Hint: `main` fills the record before it calls anything.)
2. **Which layout?** `FUN_00401180` and `FUN_004011c9` compute the same number. State, with the instructions that show it, the element sizes each one assumes. If `n` is a million, how many bytes must each version read to compute the sum (Book 1, Chapter 16)?
3. **Another list in curl.** The function `curl_slist_free_all` frees a whole list. Find it in the stripped curl (it is near `slist_append`, at file address `0x4b9d0`) and show from its instructions that it uses the node layout of §12.5.
4. **The tags.** From `shape_measure` alone, state the three tag values, the offsets each arm reads and their widths. Which value of the tag does *not* have an arm of its own?
5. **The vtable of `Bird`.** From the stripped `animals` binary, list the six words of `Bird`'s vtable at `0x402020` and, for the four functions, say which are inherited and which are overridden relative to `Dog`'s vtable.
6. **Predict the padding.** `samples/padding.c` declares three structures. Predict every offset and size by hand, then run `out/padding` and the symbol build's `ptype /o`.

## 12.16 Independent challenge

`out/inventory` is a stripped program with three data structures, in the same style as the lab (its source is in `samples/inventory.c`; do not read it yet). Recover **all three** as C declarations: field offsets, widths and the structure sizes, with the functions that use each, and say what each might be (the program prints three results). Write your findings as a short report (Chapter 1's log format). The checker compares your offsets with `ptype /o` of the symbol build.

## 12.17 Documentation exercise

Read the `ptype /o` section of the GDB manual (the chapter "Examining the Symbol Table", the entry for `ptype`; online at `sourceware.org/gdb/current/onlinedocs/gdb.html`). Then answer from an experiment, not from memory: how does `ptype /o` print a structure that contains **bit-fields**? Compile a small structure with three bit-fields and one ordinary field, and report what the offset column shows.

## 12.18 Summary

- A structure in a binary is *implied*, by offsets, widths, strides and constants that repeat. Keep **observation** and **inference** apart, and write how sure you are.
- An array shows as a stride (a pointer that moves by a constant, or an index with a scale). The element size is the stride; if the loop reads less than a stride, the elements are records. A scale of 1, 2, 4 or 8 with several bases is columns.
- A record is the set of offsets used with one base; widths are the field sizes; holes are padding or fields nobody reads; the size is a stride, an allocation, or the end of the last field rounded to the strictest alignment.
- A list is a loop over `p = [p+k]` ending at null. A tree has two such pointers and recursion. A hash table is a multiply, a mask or remainder, an array of pointers and a chain. A growable array compares two fields, doubles one and calls `realloc`. A ring buffer masks with a small constant.
- A switch on the first field, with arms that read the *same* offsets as different widths, is a tagged union. A first word that is loaded before an indirect call is a vtable pointer; the vtable's second word leads to the type information, which names the class and its base.
- Allocation sizes are the best size evidence. `constant + variable` means a header followed by inline data.
- In Ghidra, a type is a hypothesis you have made executable: define the structure, apply it, read the decompiler's new output, and check it against the running program.

## 12.19 What to carry forward

- **Chapter 13** reads the same code for the *flow* between the structures: loops, branches, state machines and dispatch tables, and recovers curl's transfer state machine.
- **Chapter 14** follows data out of the program: the system calls and library calls that move these structures to files and sockets.
- **Chapter 16** (PE/COFF) and the Windows chapters meet the same structures built by a different compiler: MSVC's vtables, RTTI and `std::` containers.
- The recovered `curl_slist` and hash table are used again in Chapter 14 (headers on the wire) and in the clean-room chapters (documenting an interface).
