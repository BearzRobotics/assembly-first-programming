# Appendix L — Common Data Structures as They Appear in Binaries

A binary has no types: a structure is a size, some offsets, and the habit of the code that uses them. This appendix lists the structures a reverse engineer meets, the *access pattern* that gives each one away, and how big and how padded it is. The layouts below were printed by the program itself (`samples/out/appdemo layout`, `gcc` 15.2.0, x86-64 Linux) and the access patterns are disassembly of the same program (`samples/dis.sh`), re-checked by `make test`. Alignment and padding rules are those of the System V ABI ([Appendix D](D-system-v-amd64-calling-convention.md)); the Windows rules for the same types differ in the size of `long` ([Appendix E](E-microsoft-x64-calling-convention.md)). The method for recovering structures from a real program is [Chapter 11](../chapters/11-reconstructing-data-structures/README.md) (where Ghidra's structure editor is used); [Appendix K](K-compiler-generated-code-patterns.md) shows the code around them.

## L.1 Sizes, alignment and padding

A field is aligned to its own size (a 4-byte `int` at a multiple of 4, an 8-byte pointer or `double` at a multiple of 8) and the whole structure to its largest member, so the compiler inserts **padding**. The four structures of the sample, as the compiler laid them out (offsets in bytes):

<!-- run: samples/out/appdemo layout -->
```text
node 16 key@0 next@8
rec 24 tag@0 count@4 weight@8 name@16
vec 16 data@0 len@8 cap@12
ops 16 apply@0 label@8
long 8 pointer 8 int 4
```

```text
 struct node: 16 bytes
 +-------------+-------------+--------------------------+
 | key  (int)  | padding     | next  (pointer)          |
 | 0..3        | 4..7        | 8..15                    |
 +-------------+-------------+--------------------------+

 struct rec: 24 bytes
 +------+---------+-------------+--------------------------+-----------------+----------+
 | tag  | padding | count (int) | weight (double)          | name[6]         | padding  |
 | 0    | 1..3    | 4..7        | 8..15                    | 16..21          | 22..23   |
 +------+---------+-------------+--------------------------+-----------------+----------+

 struct vec: 16 bytes
 +--------------------------+-------------+-------------+
 | data  (pointer)          | len (uint)  | cap (uint)  |
 | 0..7                     | 8..11       | 12..15      |
 +--------------------------+-------------+-------------+
```

Three things to take from it: (1) `struct node` is 16 bytes though it has a 4-byte and an 8-byte field, because `next` must sit at 8; (2) `struct rec` has a hole after `tag`; (3) the size of the structure is a multiple of its alignment, so arrays of them keep every element aligned. A size like 24 passed to `malloc` and fields at 0, 4, 8, 16 are what you will see; the gaps are the evidence of padding, not unused fields.

## L.2 Recognizing each structure

| Structure | The pattern in the code | Notes |
|---|---|---|
| **Scalar variable** | a fixed address (`[rip+X]` or `[0x404030]`) in `.data`/`.bss` | global; a stack slot `[rsp+N]` / `[rbp-N]` for a local |
| **Array of scalars** | `[base + index*size]` with size 1, 2, 4 or 8 (the scale factor) | `size` is the element size; a loop that adds the element size each pass is the same array |
| **Structure** | the same register used with several constant offsets: `[rdi]`, `[rdi+8]`, `[rdi+0x10]` | the pointer is the structure's address; the largest offset plus its field's size bounds the size; an allocator's size argument confirms it |
| **Array of structures** | `base + index*sizeof` computed with `shl`/`imul`/`lea` then a constant field offset | `shl rax, 4` is a 16-byte element, as in L.4 |
| **Linked list** | a loop whose step is `mov rdi, [rdi+OFFSET]` and whose test is `test rdi, rdi` | the `OFFSET` is the *next* field; a second pointer at another offset suggests a doubly linked list |
| **Growable array (vector)** | three fields: a pointer, a length, a capacity; the code compares length to capacity, doubles, calls `realloc` | [Appendix K](K-compiler-generated-code-patterns.md) K.4 |
| **Function-pointer table** | an array of code addresses in `.rodata` or `.data`, called with `call [base + index*8]` | a dispatch table or a C++ vtable: L.4 |
| **String** | a pointer to bytes ending in a zero byte; `strlen`, `strcmp`, `strcpy` calls | Pascal-style (length first) and wide (UTF-16 on Windows) strings exist; find the code that measures it |
| **Binary tree** | two pointers in a structure, followed left or right depending on a comparison; recursion or a loop with a pointer | the key's comparison tells you whether it is a search tree |
| **Hash table** | an array of buckets (pointers); an index computed as `hash & (size - 1)` or `hash % size`; a chain followed with a `next` pointer | the mask or modulus gives the size; the hash function is its own small loop (multiply and xor) |
| **Ring buffer** | an array and two indices that wrap with `& (size - 1)` or a compare-and-reset | head and tail |
| **Union / variant** | a *tag* field tested first, then different offsets used on the same address depending on its value | the same bytes used as different types |
| **Bit flags** | `test reg, MASK` / `or reg, MASK` / `and reg, ~MASK` | each mask is a named flag |

## L.3 Following a field in the code

The pointer-chasing loop of the sample (`for (; n; n = n->next) s += n->key`): `[rdi]` is `key` (offset 0 in the layout above), `[rdi+8]` is `next` (offset 8), and the loop ends when `rdi` becomes null:

<!-- run: samples/dis.sh samples/out/appdemo sum -->
```text
test   rdi,rdi
je     4011fc <sum+0x1d>
mov    eax,0x0
nop    DWORD PTR [rax+0x0]
add    eax,DWORD PTR [rdi]
mov    rdi,QWORD PTR [rdi+0x8]
test   rdi,rdi
jne    4011f0 <sum+0x11>
ret
mov    eax,0x0
ret
```

From this alone, without any source, you can write down a structure of at least 12 bytes with an `int` at 0 and a pointer at 8, which, rounded up to alignment, is the 16 bytes that the allocation in `push` asked for (`mov edi, 0x10`; [Appendix K](K-compiler-generated-code-patterns.md) K.4). That agreement between the largest offset, the field sizes and the allocation size is the check you should always make. The vector of the sample is the same exercise with three fields; the test `cmp [rdi+8], eax` against `[rdi+0xc]` compares `len` (8) with `cap` (12), and `[rdx+rax*4]` is the `int` array behind `data`:

<!-- run: samples/dis.sh samples/out/appdemo vec_push | head -14 -->
```text
push   rbp
push   rbx
sub    rsp,0x8
mov    rbx,rdi
mov    ebp,esi
mov    eax,DWORD PTR [rdi+0xc]
cmp    DWORD PTR [rdi+0x8],eax
je     40122d <vec_push+0x2b>
mov    rdx,QWORD PTR [rbx]
mov    eax,DWORD PTR [rbx+0x8]
lea    ecx,[rax+0x1]
mov    DWORD PTR [rbx+0x8],ecx
mov    eax,eax
mov    DWORD PTR [rdx+rax*4],ebp
```

## L.4 A table of function pointers

`struct ops { int (*apply)(int); const char *label; }` is 16 bytes: the pointer at 0 and the string pointer at 8 (see the layout above). The program has a table of two of them, chosen by `argc & 1`. In `main`, the index becomes a byte offset by `shl rax, 4` (element size 16) and the call goes through the table with the field offset 0:

<!-- run: samples/dis.sh samples/out/appdemo main | sed -n '41,44p' -->
```text
and    eax,0x1
shl    rax,0x4
mov    edi,r12d
call   QWORD PTR [rax+0x402060]
```

In memory, the table at `0x402060` holds, in order, `apply` and `label` for each of the two entries; GDB can print the code addresses as symbols (the sample is not stripped, so it knows `table`, `twice` and `neg`) and the labels as strings:

<!-- run: gdb -q -batch -ex 'set debuginfod enabled off' -ex 'x/4a 0x402060' -ex 'x/s *(char**)0x402068' -ex 'x/s *(char**)0x402078' samples/out/appdemo 2>&1 | tail -4 | tr -s '\t ' ' ' -->
```text
0x402060 <table>: 0x401160 <twice> 0x4020ea
0x402070 <table+16>: 0x401164 <neg> 0x4020f0
0x4020ea: "twice"
0x4020f0: "neg"
```

A C++ object with virtual functions begins with a pointer to a table like this one (the *vtable*); a call through it has the same two-step shape: load the table from `[object]`, then `call [table + 8*n]`. [Chapter 11](../chapters/11-reconstructing-data-structures/README.md) reports what the compilers did on the labs; the MSVC layout of vtables and run-time type information is from the documentation and was not tested.

## L.5 What the decompiler gets wrong about them

Ghidra shows a structure access as pointer arithmetic (`*(int *)(param_1 + 8)`) until you give the variable a type; once you create the structure and retype the parameter, the same code becomes `param_1->next`. It cannot know the structure from the code alone when the layout is only partly used (an unused field leaves no trace), when two structures share a prefix (a common header followed by different bodies), or when a field is only ever reached through a computed index. Treat the structure you recover as a *hypothesis*, record which functions use which offsets, and revise it when a new function contradicts it ([Appendix Q](Q-reverse-engineering-report-template.md) has a table for exactly that).
