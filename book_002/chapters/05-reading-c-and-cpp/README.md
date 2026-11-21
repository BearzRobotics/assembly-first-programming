# Chapter 5 — Reading C and C++

<!-- diagrams: 2 -->

**Prerequisites:** Book 2, Chapter 4 (reading disassembly), and from Book 1 [Chapter 9](../../../book_001/chapters/09-functions/README.md) (functions and the System V convention), [Chapter 12](../../../book_001/chapters/12-records/README.md) (records: the layout of a structure in memory) and [Chapter 25](../../../book_001/chapters/25-c-ffi/README.md) (the C ABI, calling C from assembly). You need `gcc`, `g++`, `objdump`, `nm`, and (for the Ghidra parts) Ghidra 12.2 as set up in Chapter 2.

**By the end of this chapter you can:**
- Read the C declarations, operators, pointers, structures, loops and function calls that make up almost all of a decompiler's output.
- Say, for each C construct, which instructions it is made of, and use that to **check** what the decompiler claims.
- Translate Ghidra's notation (`param_1`, `local_10`, `uVar1`, `undefined8`, `*(int *)(p + 4)`, `(**(code **)(*p + 0x10))(p)`) back into the C a person would write.
- Recognize the few C++ features you will meet in a binary: member functions and `this`, constructors, `new` and `delete`, virtual functions and vtables, mangled names.
- Write down what a function does in C, and prove it by running it.

Chapter 6 introduces Ghidra, and Ghidra's main view is the **Decompiler**: it shows you every function as C. You do not need to *write* C for that, but you do need to *read* it, and quickly, because the decompiler's output is a **hypothesis** about the assembly, and you can only test a hypothesis you understand. This chapter is a reading course in the C you will see, and it is built on what you already know: for every construct we start from the instructions (Chapter 4), then show the C, then show what Ghidra prints. The assembly stays the authority; the C is a shorthand for it.

It is not a complete C course. It leaves out everything a decompiler never shows (the preprocessor, most of the standard library, `const` correctness) and says so where that matters (§5.10). If you want to *write* C, learn it from a book on C; this chapter only needs you to be able to read it.

The lab program is [`samples/cdemo.c`](samples/cdemo.c): nine small functions, each one idea, and a `main` that calls them. Every function is marked `noinline` so that it stays a function at `-O1`. It was built two ways (the `Makefile` has the commands): `out/cdemo_o0`, no optimization, with the symbols left in (so that Ghidra shows real function names), and `out/cdemo_o1`.

<!-- run: ./out/cdemo_o0 -->
<!-- run: ./out/cdemo_o0 -->
```text
widths   -91
shifts   -116
logic    1 -1 0
element  12
field    202
count    5
total    18
pick     50 -1
apply    121
```

## 5.1 What the decompiler gives you, and what you must supply

Here is a whole function, from the source to the decompiler's output. The source:

<!-- listing: samples/cdemo.c:14-17 -->
```c
NOINLINE int widths(signed char c, unsigned char uc, short s, unsigned u, long l)
{
    return c + uc + s + (int)(u >> 1) + (int)l;
}
```

and what Ghidra's Decompiler prints for the same function in `out/cdemo_o0`:

<!-- run: ../../tools/ghidra.sh out/cdemo_o0 decompile widths -->
```text
int widths(char param_1,byte param_2,short param_3,uint param_4,int param_5)

{
  return (param_4 >> 1) + (int)param_1 + (uint)param_2 + (int)param_3 + param_5;
}
```

Four things to notice, because they are true of every function you will read:

1. **The signature is a guess made from the registers.** Ghidra saw which argument registers the function reads, and with what width, and named them `param_1` to `param_5` in order: the System V convention (Chapter 4) put them in `rdi`, `rsi`, `rdx`, `rcx`, `r8`. The *names* are gone; the *order* is real.
2. **The types are guesses too.** `char param_1` and `byte param_2` are right (signed and unsigned: §5.2 shows how the machine code says so). But the source's fifth parameter was a `long`, and Ghidra says `int`: the function only ever uses the low 32 bits of `r8` (`(int)l`), so that is all the machine code shows.
3. **The expression was re-ordered and re-parenthesized.** The source says `c + uc + s + (u >> 1) + l`; the decompiler prints `(param_4 >> 1) + ... `. Addition does not care about order, and the compiler chose one.
4. **Casts appear where a narrow value is widened**: `(int)param_1`, `(uint)param_2`. These are the C spelling of `movsx` and `movzx`, which is where we start.

## 5.2 Types: how wide, and signed or unsigned

C's integer types are a size and a signedness. On Linux x86-64 (the **LP64** model of the System V ABI) the sizes are fixed, and the machine code makes them visible through the *register name* and the *operand size*:

| C type | Size | Register (low part) | Memory operand | Ghidra says |
|---|---|---|---|---|
| `char`, `signed char` | 1 byte | `al` | `BYTE PTR` | `char` |
| `unsigned char`, `uint8_t` | 1 byte | `al` | `BYTE PTR` | `byte` (or `uchar`) |
| `short`, `int16_t` | 2 bytes | `ax` | `WORD PTR` | `short` |
| `unsigned short`, `uint16_t` | 2 bytes | `ax` | `WORD PTR` | `ushort` |
| `int`, `int32_t` | 4 bytes | `eax` | `DWORD PTR` | `int` |
| `unsigned`, `uint32_t` | 4 bytes | `eax` | `DWORD PTR` | `uint` |
| `long`, `long long`, `int64_t`, `size_t` | 8 bytes | `rax` | `QWORD PTR` | `long`, `longlong`, `ulong` |
| any pointer | 8 bytes | `rax` | `QWORD PTR` | `type *` (or `long`, if unsure) |
| `float`, `double` | 4, 8 bytes | `xmm0` | `DWORD`/`QWORD PTR` | `float`, `double` |
| `bool` (`_Bool`) | 1 byte | `al` | `BYTE PTR` | `bool` |

Ghidra also has types that say *"I know the size and nothing else"*: `undefined1`, `undefined2`, `undefined4`, `undefined8`. Whenever you see one, the decompiler had no evidence about signedness or pointer-ness. It is the honest answer; do not read it as an error. (On 64-bit Windows `long` is 4 bytes: Chapter 23 shows the difference.)

**Signedness is not stored.** A byte is 8 bits; whether it is `-1` or `255` is a matter of *which instruction reads it*. Here is `widths` at `-O0`, where the arguments are first stored in the frame and then read back:

<!-- run: ./show.sh out/cdemo_o0 widths -->
<!-- run: ./show.sh out/cdemo_o0 widths -->
```text
0000000000401126 <widths>:
  401126:       push   rbp
  401127:       mov    rbp,rsp
  40112a:       mov    eax,edx
  40112c:       mov    DWORD PTR [rbp-0x10],ecx
  40112f:       mov    QWORD PTR [rbp-0x18],r8
  401133:       mov    edx,edi
  401135:       mov    BYTE PTR [rbp-0x4],dl
  401138:       mov    edx,esi
  40113a:       mov    BYTE PTR [rbp-0x8],dl
  40113d:       mov    WORD PTR [rbp-0xc],ax
  401141:       movsx  edx,BYTE PTR [rbp-0x4]
  401145:       movzx  eax,BYTE PTR [rbp-0x8]
  401149:       add    edx,eax
  40114b:       movsx  eax,WORD PTR [rbp-0xc]
  40114f:       add    edx,eax
  401151:       mov    eax,DWORD PTR [rbp-0x10]
  401154:       shr    eax,1
  401156:       add    eax,edx
  401158:       mov    rdx,QWORD PTR [rbp-0x18]
  40115c:       add    eax,edx
  40115e:       pop    rbp
  40115f:       ret
```

Read the middle. `movsx edx,BYTE PTR [rbp-0x4]` loads the first argument **sign-extending** it to 32 bits: the source type was `signed char`. `movzx eax,BYTE PTR [rbp-0x8]` loads the second **zero-extending**: `unsigned char`. `movsx eax,WORD PTR [rbp-0xc]` is the `short`. The third argument is `shr eax,1`: a **logical** shift, filling with zeros, which is how an *unsigned* `>> 1` is compiled (§5.3). And the last, `r8`, is stored as a full `QWORD PTR` but added as `eax`: 32 bits of it are used.

That is the rule for reading any type from assembly: **the width comes from the operand size, the signedness from the choice of extending instruction, shift, comparison jump or division** (`movsx`/`movzx`, `sar`/`shr`, `jl`/`jb`, `idiv`/`div`). Ghidra applies the same rule, and when it has no such instruction to look at it prints `undefined4` and stops guessing.

**Integer promotion.** C does arithmetic on at least an `int`: `c + uc` is not done on bytes, it is done on 32-bit values that the `movsx`/`movzx` above produced. The decompiler's `(int)param_1 + (uint)param_2` is the same promotion, written out.

## 5.3 Declarations and operators

A **declaration** names a variable and a type: `int sum = 0;`. In the decompiler you will see all the declarations of a function gathered at the top, before the first statement; the source need not have been written that way. Ghidra's local names are `local_` plus the offset from the frame (`local_10`: the variable at `rbp-0x10`) or `<type letter>Var<n>` for a value that lived in a register: `iVar1` (an `int`), `uVar1` (`uint`), `lVar1` (`long`), `pCVar1` (a pointer to a type named `C...`), `cVar1` (`char`), `bVar1` (`byte`), `dVar1` (`double`). The letter is Ghidra's guess at the type; the number only counts.

The operators you need are few. Here is each with its assembly:

| C | Meaning | Instruction(s) |
|---|---|---|
| `a + b`, `a - b` | add, subtract | `add`, `sub` (or `lea`: Chapter 4) |
| `a * b` | multiply | `imul` (or `lea`, `shl`, and a magic multiplication: Chapter 7) |
| `a / b`, `a % b` | divide, remainder | `idiv` signed, `div` unsigned; the remainder is `rdx` |
| `a & b`, `a \| b`, `a ^ b`, `~a` | bit operations | `and`, `or`, `xor`, `not` |
| `a << n` | shift left | `shl` (or `sal`) |
| `a >> n` | shift right | `sar` if `a` is signed, `shr` if unsigned |
| `a == b`, `a < b`, ... | comparison, giving 0 or 1 | `cmp` then `setcc`, or a jump |
| `!a` | logical not | `test` then `sete` |
| `a && b`, `a \|\| b` | and, or: **the second is evaluated only if needed** | two jumps, not one instruction |
| `c ? x : y` | conditional | a jump, or `cmovcc` |
| `a = b` | assignment | `mov` |
| `i++`, `i += 2` | update | `add DWORD PTR [..], n` |
| `(type) a` | cast | `movsx`, `movzx`, `movsxd`/`cdqe`, or nothing |

The two shifts are worth seeing. `shifts(int a, unsigned b)` computes `(a >> 2) + (b >> 2) + (a << 3)`:

<!-- listing: samples/cdemo.c:19-22 -->
```c
NOINLINE int shifts(int a, unsigned b)
{
    return (a >> 2) + (int)(b >> 2) + (a << 3);
}
```

<!-- run: ./show.sh out/cdemo_o0 shifts -->
```text
0000000000401160 <shifts>:
  401160:       push   rbp
  401161:       mov    rbp,rsp
  401164:       mov    DWORD PTR [rbp-0x4],edi
  401167:       mov    DWORD PTR [rbp-0x8],esi
  40116a:       mov    eax,DWORD PTR [rbp-0x4]
  40116d:       sar    eax,0x2
  401170:       mov    edx,eax
  401172:       mov    eax,DWORD PTR [rbp-0x8]
  401175:       shr    eax,0x2
  401178:       add    edx,eax
  40117a:       mov    eax,DWORD PTR [rbp-0x4]
  40117d:       shl    eax,0x3
  401180:       add    eax,edx
  401182:       pop    rbp
  401183:       ret
```

`sar` for the signed `a`, `shr` for the unsigned `b`, and `a << 3` is `shl` (the compiler may use `lea` instead; Chapter 7). Ghidra turns that back into this:

<!-- run: ../../tools/ghidra.sh out/cdemo_o0 decompile shifts -->
```text
int shifts(int param_1,uint param_2)

{
  return param_1 * 8 + (param_1 >> 2) + (param_2 >> 2);
}
```

The decompiler is right, and it shows you something about itself: it knows `param_1` is signed (`int`) and `param_2` unsigned (`uint`) only *because* of `sar` against `shr`. It also wrote `param_1 * 8` for `a << 3`: for a decompiler a shift left is multiplication by a power of two, and both are the same instruction.

**Short-circuit operators are control flow.** `&&` and `||` are not operators in the machine's sense: they are jumps that skip the second test. Here is `logic`:

<!-- listing: samples/cdemo.c:24-31 -->
```c
NOINLINE int logic(int a, int b)
{
    if (a > 0 && b > 0)
        return 1;
    if (a < 0 || b < 0)
        return -1;
    return 0;
}
```

<!-- run: ../../tools/ghidra.sh out/cdemo_o0 decompile logic -->
```text
undefined8 logic(int param_1,int param_2)

{
  undefined8 uVar1;

  if ((param_1 < 1) || (param_2 < 1)) {
    if ((param_1 < 0) || (param_2 < 0)) {
      uVar1 = 0xffffffff;
    }
    else {
      uVar1 = 0;
    }
  }
  else {
    uVar1 = 1;
  }
  return uVar1;
}
```

Do not be alarmed that it does not look like the source. The compiler laid the two tests out as a chain of jumps, and the decompiler built from the jumps the *nested* `if` that is equivalent: `(param_1 < 1) || (param_2 < 1)` is the **negation** of `a > 0 && b > 0` (for an `int`, `a > 0` and `a >= 1` are the same, and the compiler's jump skips the body when the condition is *false*; see Chapter 4). The function has one `return` where the source had three, because the decompiler gave it a result variable, and that variable is typed `undefined8`: the function's result was written to `eax`, and Ghidra could not tell whether the caller reads `eax` or `rax`. It is an `int` in the source. When a result looks too wide, look at how the *callers* use it.

## 5.4 Pointers

A **pointer** is an address. `int *p` is a variable that holds the address of an `int`. There are four operations, and you already know each in assembly:

| C | Meaning | Assembly |
|---|---|---|
| `*p` | the value `p` points to | `mov eax, DWORD PTR [rdi]` |
| `&x` | the address of `x` | `lea rax, [rbp-0x14]` |
| `p[i]` | element `i`: `*(p + i)` | `mov eax, DWORD PTR [rdi+rsi*4]` |
| `p + 1` | the next element: **adds `sizeof(*p)`**, not 1 | `add rdi, 4` |

The last row is the thing to hold on to. **Pointer arithmetic is scaled by the size of the pointed-to type**, so for an `int *p`, `p + 1` is 4 bytes further on, and the compiler emits a 4 somewhere. In reverse engineering, *that 4 is how you recover the element type*. `element(const int *p, int i)` returns `p[i] + *(p + 1) + p[0]`:

<!-- listing: samples/cdemo.c:33-36 -->
```c
NOINLINE int element(const int *p, int i)
{
    return p[i] + *(p + 1) + p[0];
}
```

<!-- run: ./show.sh out/cdemo_o0 element -->
```text
00000000004011bb <element>:
  4011bb:       push   rbp
  4011bc:       mov    rbp,rsp
  4011bf:       mov    QWORD PTR [rbp-0x8],rdi
  4011c3:       mov    DWORD PTR [rbp-0xc],esi
  4011c6:       mov    eax,DWORD PTR [rbp-0xc]
  4011c9:       cdqe
  4011cb:       lea    rdx,[rax*4+0x0]
  4011d3:       mov    rax,QWORD PTR [rbp-0x8]
  4011d7:       add    rax,rdx
  4011da:       mov    edx,DWORD PTR [rax]
  4011dc:       mov    rax,QWORD PTR [rbp-0x8]
  4011e0:       add    rax,0x4
  4011e4:       mov    eax,DWORD PTR [rax]
  4011e6:       add    edx,eax
  4011e8:       mov    rax,QWORD PTR [rbp-0x8]
  4011ec:       mov    eax,DWORD PTR [rax]
  4011ee:       add    eax,edx
  4011f0:       pop    rbp
  4011f1:       ret
```

`mov eax,DWORD PTR [rbp-0xc]` and `cdqe` load `i` and **sign-extend it to 64 bits** (a 32-bit index added to a 64-bit pointer must be widened first); `lea rdx,[rax*4+0x0]` multiplies by 4, `sizeof(int)`; adding that to `p` and loading a `DWORD` is `p[i]`. Then `add rax,0x4` and a load: that is `*(p + 1)`, with the 1 already multiplied by 4. And the last load, from `[rax]` with no offset, is `p[0]`. Now the decompiler:

<!-- run: ../../tools/ghidra.sh out/cdemo_o0 decompile element -->
```text
int element(int *param_1,int param_2)

{
  return *param_1 + param_1[param_2] + param_1[1];
}
```

`int *param_1` and `param_1[param_2]`: Ghidra found the scaled index and recovered both the pointer type and the array syntax. And it has put `param_1[1]` where we wrote `*(p + 1)`: for C the two are the same thing by definition (`a[i]` *means* `*(a + i)`), so the decompiler chooses the tidier form. **Reading rule: `*(p + n)`, `p[n]` and `n[p]` are one expression.**

Not every pointer is recovered so well. When Ghidra did not see an array or a structure being indexed, it falls back on **an address plus a byte offset and a cast**:

```c
*(int *)(param_1 + 0xc)
```

Read this from the inside out. `param_1 + 0xc`: the address 12 bytes past the start (here `param_1` is a plain integer, `long`, so the addition is in bytes: no scaling). `(int *)(...)`: pretend that address holds an `int`. The leading `*`: read it. So this is "the 4-byte integer at offset `0xc` of whatever `param_1` points to". It is how you read a **field** of a structure that Ghidra does not know yet (§5.6), and you will see it constantly. Note the contrast: on a pointer *typed* `int *`, `+ 1` means 4 bytes; on a `long` or a `byte *`, `+ 1` means 1.

Two more pointer forms. A **pointer to a pointer** (`char **argv`) is a pointer to a table of addresses, and it is indexed with a scale of 8, because each element is itself an address. A **function pointer** is an address that is called: `int (*f)(int)` is "a pointer to a function taking an `int` and returning an `int`". In assembly it is `call rdx` or `call QWORD PTR [rax+0x10]`, a call *through a register or a memory operand* instead of to a fixed address. `apply` calls the function it is given and adds one:

<!-- listing: samples/cdemo.c:71-74 -->
```c
NOINLINE int apply(int (*f)(int), int x)
{
    return f(x) + 1;
}
```

<!-- run: ../../tools/ghidra.sh out/cdemo_o0 decompile apply -->
```text
int apply(code *param_1,undefined4 param_2)

{
  int iVar1;

  iVar1 = (*param_1)(param_2);
  return iVar1 + 1;
}
```

`code *param_1` is Ghidra's type for "a pointer to code, signature unknown"; `(*param_1)(param_2)` is the call through it. A cast to `(code *)` in the decompiler's output, or a pointer to `code`, always means *an indirect call*, and an indirect call is always worth a look: it is where the program decides at run time what to run (§5.11 and the `switch` of §5.7 meet it again).

## 5.5 Arrays and strings

An **array** is a run of elements of one type; in an expression its name is the address of the first. `int v[4]` in a function is 16 bytes in the frame, and `v[i]` is `[rbp-0x20+i*4]`, with a scale. A **string** is an array of `char` that ends with a byte 0 (the *NUL*). There is no string type: `"hello"` is the address of 6 bytes in `.rodata` (Chapter 3), and a function that takes a `const char *` receives that address. Here is the standard loop on one, a `strlen`:

<!-- listing: samples/cdemo.c:43-49 -->
```c
NOINLINE unsigned long count(const char *s)
{
    unsigned long n = 0;
    while (*s++)
        n++;
    return n;
}
```

<!-- run: ../../tools/ghidra.sh out/cdemo_o0 decompile count -->
```text
long count(char *param_1)

{
  char *local_20;
  long local_10;

  local_10 = 0;
  local_20 = param_1;
  while (*local_20 != '\0') {
    local_10 = local_10 + 1;
    local_20 = local_20 + 1;
  }
  return local_10;
}
```

`*s++` reads the byte `s` points to, then advances `s`; the loop stops at the byte 0. In the decompiler's version the two parts are separate, and the stopping test is `!= '\0'`: the literal `'\0'` is C for the byte 0, and `'a'` is the byte 97. Notice also what is *not* here: no `strlen`, and no length stored anywhere. The length of a C string is **not data**; it is found by walking to the NUL. When you see a loop like this, you are looking at `strlen`, whatever the programmer called it.

`local_10` and `local_20` are the frame variables (`n` and `s`: the compiler kept both in memory at `-O0`, which Chapter 7 explains). The decompiler gave the parameter its real type, `char *`, because it saw the byte loads.

A **loop over an array** is the `for` of `total`:

<!-- listing: samples/cdemo.c:51-57 -->
```c
NOINLINE int total(const int *a, int n)
{
    int sum = 0;
    for (int i = 0; i < n; i++)
        sum += a[i];
    return sum;
}
```

<!-- run: ../../tools/ghidra.sh out/cdemo_o0 decompile total -->
```text
int total(long param_1,int param_2)

{
  int local_10;
  int local_c;

  local_c = 0;
  for (local_10 = 0; local_10 < param_2; local_10 = local_10 + 1) {
    local_c = local_c + *(int *)(param_1 + (long)local_10 * 4);
  }
  return local_c;
}
```

A `for (init; test; step)` is the three parts in a fixed place: the initial value before the loop, the test at the top (or, in optimized code, at the bottom), the step at the end of the body. Notice `(long)local_10 * 4`: the index widened to 64 bits (the `cdqe` from before) and **scaled by 4**. The 4 says the element is 4 bytes wide, and the pointer arithmetic is in bytes because `param_1` is a `long` here, not an `int *`: Ghidra did not retype the parameter as a pointer, and the `* 4` is the evidence. **That is how you recover `int a[]`**: a loop that adds `4 * i` to a base. In Chapter 6 you will retype `param_1` to `int *` by hand and watch the expression turn into `a[i]`.

## 5.6 Structures

A **structure** is a group of fields of different types, laid out one after the other in memory with *padding* so that each field is aligned to its own size (Book 1, Chapter 12). The structure of the lab program is:

<!-- listing: samples/cdemo.c:5-10 -->
```c
typedef struct {
    uint32_t id;
    int32_t balance;
    uint16_t flags;
    char name[12];
} rec_t;
```

A `typedef` just gives a type a short name. The layout in memory is:

```text
 offset   0        4        8    10                    22  24
          +--------+--------+----+---------------------+---+
          |   id   |balance |flag|  name[0..11]        |pad|
          +--------+--------+----+---------------------+---+
            4 bytes  4 bytes  2 B   12 bytes              2 B
```

`id` is at 0, `balance` at 4, `flags` at 8 (a 2-byte field must start at an even offset; it does), `name` at 10, and the structure is padded to 24 bytes so that an array of them keeps every `id` 4-byte aligned. The point for us: **the field `r->name[3]` is at offset 10 + 3 = 13 = `0xd`.**

`field` adds three of them: `r->balance + r->flags + r->name[3]`. Here is the instruction listing; every field access is `[rax+offset]` with the size of the load (`DWORD`, `WORD`, `BYTE`) telling the field's width:

<!-- run: ./show.sh out/cdemo_o0 field -->
```text
00000000004011f2 <field>:
  4011f2:       push   rbp
  4011f3:       mov    rbp,rsp
  4011f6:       mov    QWORD PTR [rbp-0x8],rdi
  4011fa:       mov    rax,QWORD PTR [rbp-0x8]
  4011fe:       mov    edx,DWORD PTR [rax+0x4]
  401201:       mov    rax,QWORD PTR [rbp-0x8]
  401205:       movzx  eax,WORD PTR [rax+0x8]
  401209:       movzx  eax,ax
  40120c:       add    edx,eax
  40120e:       mov    rax,QWORD PTR [rbp-0x8]
  401212:       movzx  eax,BYTE PTR [rax+0xd]
  401216:       movsx  eax,al
  401219:       add    eax,edx
  40121b:       pop    rbp
  40121c:       ret
```

`[rax+0x4]` is `balance` (4 bytes, a `DWORD`); `movzx eax,WORD PTR [rax+0x8]` is `flags` (2 bytes, unsigned: zero-extended); `movzx eax,BYTE PTR [rax+0xd]` followed by `movsx eax,al` is `name[3]` (a byte, loaded and then *sign*-extended: a plain `char` is signed here). Ghidra has no structure to show, so it prints the offsets:

<!-- run: ../../tools/ghidra.sh out/cdemo_o0 decompile field -->
```text
int field(long param_1)

{
  return (int)*(char *)(param_1 + 0xd) + *(int *)(param_1 + 4) + (uint)*(ushort *)(param_1 + 8);
}
```

Read `*(ushort *)(param_1 + 8)` with the rule of §5.4: the 2-byte unsigned integer at offset 8. And `(int)*(char *)(param_1 + 0xd)`: the byte at offset `0xd`, widened. **A pointer plus a constant, cast and dereferenced, is a structure field.** If you see the same base pointer used with several different constant offsets, you are looking at a structure, and the offsets and sizes are its layout. Chapter 6 shows how to tell Ghidra the structure, after which this becomes `param_1->balance + (uint)param_1->flags + (int)param_1->name[3]`, which is the source.

Two related forms you will meet:

- A **`union`** puts several fields at the *same* offset: the same bytes read as different types. In the decompiler it appears as the same base address cast two different ways.
- An **`enum`** is a set of named integer constants. The names do not survive compilation: you see only the numbers (`case 2:`), which is why finding what a magic number *means* is a recurring part of the work.

## 5.7 Decisions, loops, and `switch`

You met these as jumps in Chapter 4. The correspondence is short:

| C | Shape of the assembly | Decompiler's spelling |
|---|---|---|
| `if (c) { A }` | `cmp`/`test`, a jump **over** `A` when `c` is false | `if (c) { A }` |
| `if (c) { A } else { B }` | the jump goes to `B`; `A` ends with a `jmp` over `B` | `if ... else ...` |
| `while (c) { A }` | a backward jump; the test may be at the top or the bottom | `while (c) { A }` |
| `for (i; c; s) { A }` | init, then a `while` whose body ends with the step | `for (...)`, if it can tell |
| `do { A } while (c)` | the test is at the bottom and jumps **back** | `do { A } while (c);` |
| `break`, `continue` | a jump to the end, or to the test | `break;`, `continue;` |
| `return x` | `mov eax, x` then a jump to (or a copy of) the epilogue | `return x;` |
| `goto L` | an unconditional jump | `goto LAB_00401234;` |
| `switch (k)` | a chain of tests, a binary search, or a **jump table** | `switch`, or nested `if`s |

The decompiler writes `goto LAB_...` when the jumps do not fit any structure it knows. It does not mean the author wrote `goto`: compilers and *obfuscators* both produce control flow that cannot be put back into `while` and `if`, and a function full of `goto` is often the interesting one.

**`switch`.** Here is the function `pick`, with five cases and a default:

<!-- listing: samples/cdemo.c:59-69 -->
```c
NOINLINE int pick(int k)
{
    switch (k) {
    case 0: return 10;
    case 1: return 20;
    case 2: return 35;
    case 3: return 50;
    case 4: return 80;
    default: return -1;
    }
}
```

At `-O0` the compiler produced a chain of comparisons, and the decompiler turned it back into `if`s, nested because it is a binary search:

<!-- run: ../../tools/ghidra.sh out/cdemo_o0 decompile pick -->
```text
undefined8 pick(int param_1)

{
  if (param_1 == 4) {
    return 0x50;
  }
  if (param_1 < 5) {
    if (param_1 == 3) {
      return 0x32;
    }
    if (param_1 < 4) {
      if (param_1 == 2) {
        return 0x23;
      }
      if (param_1 < 3) {
        if (param_1 == 0) {
          return 10;
        }
        if (param_1 == 1) {
          return 0x14;
        }
      }
    }
  }
  return 0xffffffff;
}
```

(`0x23` is 35, `0x32` is 50, `0x50` is 80, `0x14` is 20; `0xffffffff` is -1 as an unsigned 32-bit value, and the result is again `undefined8`.) At `-O1` the same function becomes a **jump table**:

<!-- run: ./show.sh out/cdemo_o1 pick -->
```text
00000000004011f5 <pick>:
  4011f5:       cmp    edi,0x4
  4011f8:       ja     40121b <pick+0x26>
  4011fa:       mov    edi,edi
  4011fc:       jmp    QWORD PTR [rdi*8+0x402008]
  401203:       mov    eax,0xa
  401208:       ret
  401209:       mov    eax,0x23
  40120e:       ret
  40120f:       mov    eax,0x32
  401214:       ret
  401215:       mov    eax,0x50
  40121a:       ret
  40121b:       mov    eax,0xffffffff
  401220:       ret
  401221:       mov    eax,0x14
  401226:       ret
```

`cmp edi,0x4` and `ja` send every value above 4 (including every negative one, which is a huge unsigned number) to the default, `mov eax,0xffffffff`. Otherwise `jmp QWORD PTR [rdi*8+0x402008]` jumps to the address stored in slot `k` of a table of 8-byte addresses at `0x402008`: an indirect jump. Five slots, five cases. Chapter 4 shows how to read the table; Ghidra reads it for you and prints a `switch`. A **`switch` statement is a lookup of a code address by number**, and the table is the map of the function.

## 5.8 Functions and calls

A function is a name for a block of code with a number of inputs (up to six in registers, the rest on the stack), and one result in `rax` (`xmm0` for a `double`). A **prototype** is the declaration of that interface without the code: `int apply(int (*f)(int), int x);`. When a function is *called*, the caller loads the arguments, `call`s, and uses `rax`. You know this from Chapter 4. Three habits help when reading the C:

1. **Count the arguments by the registers the callee reads, not by what the caller loads.** A caller often leaves other values in `rdi` and `rsi` that the callee never looks at. Ghidra's signature is made from what the callee reads, which is why `main` can show `undefined8 main(void)` and `apply` can show `undefined4 param_2`.
2. **`void` and the result.** A function whose result nobody reads is `void` in the decompiler, even if the source returned something. A function whose `rax` is read by a caller is not.
3. **Variadic functions** (`printf`) are called with the number of vector registers used in `al`. You will see `mov eax, 0` before the call: it is not an argument. Ghidra hides it.

A function that calls itself is **recursive**:

<!-- listing: samples/cdemo.c:76-81 -->
```c
NOINLINE int fact(int n)
{
    if (n <= 1)
        return 1;
    return n * fact(n - 1);
}
```

<!-- run: ../../tools/ghidra.sh out/cdemo_o0 decompile fact -->
```text
int fact(int param_1)

{
  int iVar1;

  if (param_1 < 2) {
    iVar1 = 1;
  }
  else {
    iVar1 = fact(param_1 + -1);
    iVar1 = iVar1 * param_1;
  }
  return iVar1;
}
```

The decompiler's `fact(param_1 + -1)` is `n - 1`: it writes a subtraction of a constant as the addition of a negative one, a habit of its internal representation. And `param_1 < 2` for `n <= 1` is the same trick of §5.3. A recursive function is recognized by a `call` to its own start address.

`main` is a function like any other, with one difference: the C runtime (`_start`, Chapter 4) calls it with `argc` in `edi` and `argv` in `rsi`, and what it returns is the exit status. When Ghidra shows `int main(int param_1, char **param_2)`, that is `argc` and `argv`: it is one of the few places where you can write the real names in with confidence.

## 5.9 A reading routine

Here is a routine for any decompiled function, and it is the same one you used on assembly in Chapter 4 with one more step at the start:

1. **Read the signature.** How many parameters, which are pointers (`*`), which look like integers, which are `code *`? What does it return? Remember each is a guess (§5.1).
2. **Look at the calls.** What does the function call? Library names (`printf`, `strcmp`, `operator_new`, `malloc`) tell you more than any amount of arithmetic.
3. **Find the loops and the branches.** What is being counted, and what ends it?
4. **Group the pointer uses.** The same base with several offsets is a structure; a base with a scaled index is an array; a pointer that is advanced and dereferenced is a string or buffer walk.
5. **Look at one instruction level when a cast or a constant is odd.** If a width, signedness or magic number matters, go to the disassembly (Chapter 4's method) and settle it from the instructions. Do not accept the decompiler's word.
6. **Write it down in C**, in your own names, and run it against the real function (the independent challenge does exactly that).

**When the decompiler is wrong.** The output is a rendering of the instructions in C, built by an algorithm. Things that make it wrong: types it could not know (`undefined8` where an `int` was meant), a variable that was reused for two meanings, code it could not reach, and, at `-O2` and above, code that no longer resembles the source (Chapter 7). Chapter 6 collects the cases. The defence is always the same: the assembly is the evidence, and the C is a claim about it.

## 5.10 What C leaves behind, and what it does not

Things in the source that you will **never** see in a binary:

- **Names**: of variables, parameters, structure fields, types (unless debug information is present, Chapter 7).
- **Comments**, the **preprocessor** (`#define` constants and macros are already expanded: `BUFSIZE` is just `4096` everywhere), `typedef`s and `const`.
- **`static` and `inline`**: a `static` function is an ordinary function with a local symbol, or not a function at all if the compiler pasted it into its callers (Chapter 7).
- **Types as such**: only sizes and the choice of instruction. A `struct` is offsets, an `enum` is numbers, a `bool` is a byte that is 0 or 1.

Things that *do* remain, and which you can use: the **calls** to libraries, with their names (the dynamic symbol table keeps them, Chapters 3 and 4); **strings** and other constants in `.rodata`; the **layout** of the data (every offset); and the **control flow** (more or less).

A last pointer on unusual constructs. **Undefined behaviour**: C leaves some programs unspecified (signed overflow, reading past an array), and an optimizing compiler may assume it never happens and delete code on that basis. If a check you expect is missing from the machine code, this is one cause. **`assert`** becomes a call to `__assert_fail` guarded by a test; **`abort`** and **`exit`** never return, and the decompiler knows that and may drop the code after them.

## 5.11 C++ in a binary

C++ is C with more, and the "more" shows up in a binary in a few specific shapes. The lab program [`samples/shapes.cpp`](samples/shapes.cpp) has the three you need: a class, a derived class with a **virtual function**, and `new` and `delete`.

<!-- listing: samples/shapes.cpp:4-28 -->
```cpp
class Shape {
public:
    Shape(int id) : id_(id) {}
    virtual ~Shape() {}
    virtual double area() const = 0;
    int id() const { return id_; }
private:
    int id_;
};

class Circle : public Shape {
public:
    Circle(int id, double r) : Shape(id), r_(r) {}
    double area() const override { return 3.0 * r_ * r_; }
private:
    double r_;
};

class Rect : public Shape {
public:
    Rect(int id, double w, double h) : Shape(id), w_(w), h_(h) {}
    double area() const override { return w_ * h_; }
private:
    double w_, h_;
};
```

It is built with `g++ -O0` (and `-fno-rtti`, so that the run-time type information of Chapter 12 does not distract). Five things to know.

**1. Names are mangled.** C++ allows several functions of the same name (overloading) and functions in classes and namespaces, but an object file has only one flat name per symbol. The compiler therefore encodes the full name and the parameter types into the symbol: strings such as `_ZNK6Circle4areaEv` (the *Itanium C++ ABI*, which GCC and Clang use on Linux). You do not decode them by hand: `nm -C` or `c++filt` does.

<!-- run: nm out/shapes | grep -E "total_area|CircleC2|CircleD2|Circle4area|_ZTV" -->
<!-- run: nm out/shapes | grep -E "total_area|CircleC2|CircleD2|Circle4area|_ZTV" -->
```text
0000000000401176 T _Z10total_areaPP5Shapei
0000000000401388 W _ZN6CircleC2Eid
00000000004014c0 W _ZN6CircleD2Ev
00000000004013ca W _ZNK6Circle4areaEv
0000000000402030 V _ZTV4Rect
0000000000402080 V _ZTV5Shape
0000000000402058 V _ZTV6Circle
```

<!-- run: nm -C out/shapes | grep -E "total_area|Circle::Circle|Circle::~Circle|Circle::area|vtable" -->
<!-- run: nm -C out/shapes | grep -E "total_area|Circle::Circle|Circle::~Circle|Circle::area|vtable" -->
```text
0000000000401176 T total_area(Shape**, int)
0000000000401388 W Circle::Circle(int, double)
0000000000401388 W Circle::Circle(int, double)
00000000004014e8 W Circle::~Circle()
00000000004014c0 W Circle::~Circle()
00000000004014c0 W Circle::~Circle()
00000000004013ca W Circle::area() const
0000000000402030 V vtable for Rect
0000000000402080 V vtable for Shape
0000000000402058 V vtable for Circle
```

`_ZN6CircleC2Eid` is `Circle::Circle(int, double)`: `N...E` brackets a nested name, `6Circle` is a name of 6 characters, `C2` is a constructor, and `id` are the parameter types (`i` is `int`, `d` is `double`). `_ZTV6Circle` is "the vtable for `Circle`" (item 4). Ghidra demangles these names for you.

**2. A member function is a function with a hidden first parameter, `this`.** `Circle::area() const` takes no arguments in the source, but in the machine code it takes the address of the object in `rdi`, as the first argument, and every member is read from it as a structure field. This is why the decompiler's output is so familiar after §5.6:

<!-- run: ../../tools/ghidra.sh out/shapes decompile 0x4013ca -->
```text
/* Circle::area() const */

double __thiscall Circle::area(Circle *this)

{
  return *(double *)(this + 0x10) * *(double *)(this + 0x10) * DAT_00402018;
}
```

`__thiscall` is Ghidra's name for "the first parameter is `this`". `*(double *)(this + 0x10)` is the field `r_` at offset `0x10`: the object has a hidden pointer at offset 0 (item 4) and the `int id_` of the base class at offset 8, so the first field of `Circle` itself comes next, aligned to 8, at `0x10`. (`this + 0x10` is a byte offset: Ghidra does not know the size of `Circle`.) `DAT_00402018` is a constant in `.rodata`: the `3.0` of the source.

**3. A constructor sets up the object**, and runs the base class constructor first:

<!-- run: ../../tools/ghidra.sh out/shapes decompile 0x401388 -->
```text
/* Circle::Circle(int, double) */

void __thiscall Circle::Circle(Circle *this,int param_1,double param_2)

{
  Shape::Shape((Shape *)this,param_1);
  *(undefined ***)this = &PTR__Circle_00402068;
  *(double *)(this + 0x10) = param_2;
  return;
}
```

`Shape::Shape(this, id)` is called with the same `this`: the base-class part of the object is the beginning of the derived object, which is what makes the layout of §5.6 work for inheritance. Then the vtable pointer is stored at offset 0, and the new field at `0x10`.

**4. A virtual function is a call through a table.** The line `*(undefined ***)this = &PTR__Circle_00402068` stored the **vtable pointer**: the first 8 bytes of every object of a class with virtual functions point to a table of function addresses, the *vtable* of that class, and every object of the same class points to the same one. A *virtual call* `v[i]->area()` therefore loads the vtable pointer from the object, loads the function address from a slot of it, and calls that:

<!-- run: ./show.sh out/shapes _Z10total_areaPP5Shapei -->
```text
0000000000401176 <_Z10total_areaPP5Shapei>:
  401176:       push   rbp
  401177:       mov    rbp,rsp
  40117a:       sub    rsp,0x20
  40117e:       mov    QWORD PTR [rbp-0x18],rdi
  401182:       mov    DWORD PTR [rbp-0x1c],esi
  401185:       pxor   xmm0,xmm0
  401189:       movsd  QWORD PTR [rbp-0x8],xmm0
  40118e:       mov    DWORD PTR [rbp-0xc],0x0
  401195:       jmp    4011e6 <_Z10total_areaPP5Shapei+0x70>
  401197:       mov    eax,DWORD PTR [rbp-0xc]
  40119a:       cdqe
  40119c:       lea    rdx,[rax*8+0x0]
  4011a4:       mov    rax,QWORD PTR [rbp-0x18]
  4011a8:       add    rax,rdx
  4011ab:       mov    rax,QWORD PTR [rax]
  4011ae:       mov    rax,QWORD PTR [rax]
  4011b1:       add    rax,0x10
  4011b5:       mov    rdx,QWORD PTR [rax]
  4011b8:       mov    eax,DWORD PTR [rbp-0xc]
  4011bb:       cdqe
  4011bd:       lea    rcx,[rax*8+0x0]
  4011c5:       mov    rax,QWORD PTR [rbp-0x18]
  4011c9:       add    rax,rcx
  4011cc:       mov    rax,QWORD PTR [rax]
  4011cf:       mov    rdi,rax
  4011d2:       call   rdx
  4011d4:       movsd  xmm1,QWORD PTR [rbp-0x8]
  4011d9:       addsd  xmm0,xmm1
  4011dd:       movsd  QWORD PTR [rbp-0x8],xmm0
  4011e2:       add    DWORD PTR [rbp-0xc],0x1
  4011e6:       mov    eax,DWORD PTR [rbp-0xc]
  4011e9:       cmp    eax,DWORD PTR [rbp-0x1c]
  4011ec:       jl     401197 <_Z10total_areaPP5Shapei+0x21>
  4011ee:       movsd  xmm0,QWORD PTR [rbp-0x8]
  4011f3:       leave
  4011f4:       ret
```

Follow the loads from `4011ab`: `mov rax,[rax]` takes `v[i]` (the object address), the next `mov rax,[rax]` takes **the first 8 bytes of the object: the vtable pointer**, `add rax,0x10` selects slot 2 and `mov rdx,[rax]` loads the address stored there. Then `mov rdi,...` puts the object address in `rdi` (that is `this`) and `call rdx` calls it. The result is in `xmm0` and is added to `sum`. This is the decompiler's version:

<!-- run: ../../tools/ghidra.sh out/shapes decompile total_area -->
```text
/* total_area(Shape**, int) */

double total_area(Shape **param_1,int param_2)

{
  double dVar1;
  int local_14;
  double local_10;

  local_10 = 0.0;
  for (local_14 = 0; local_14 < param_2; local_14 = local_14 + 1) {
    dVar1 = (double)(**(code **)(*(long *)param_1[local_14] + 0x10))(param_1[local_14]);
    local_10 = dVar1 + local_10;
  }
  return local_10;
}
```

`(**(code **)(*(long *)param_1[local_14] + 0x10))(param_1[local_14])` reads like noise, but you can now take it apart from the inside: `param_1[local_14]` is the object; `*(long *)` of it is the vtable pointer; `+ 0x10` selects the slot; the outer `*` loads the function address from the slot, `(code **)` says it is the address of code; and the whole is called with the object as its argument. **The shape `(**(code **)(*p + N))(p, ...)` is a virtual call to slot `N / 8` of the object `p`.** Slots 0 and 1 (offsets 0 and 8) are the two destructors; the first virtual function the programmer declared comes next: `area` at `0x10`. (`main` calls the one at offset `8` to destroy an object: the "deleting" destructor, which also frees the memory.) The *Itanium* ABI fixes all of this, so every GCC and Clang program has the same layout. Chapter 12 builds the vtables by hand from a binary.

**5. `new` and `delete`.** `new Circle(1, 2.0)` is a call to `operator new(24)` (the size of the object: 8 for the vtable pointer, 4 for `id_` and 4 of padding, 8 for `r_`) followed by the constructor, and `delete p` is a call through the vtable to the deleting destructor. Both are ordinary calls with recognizable names:

<!-- run: ../../tools/ghidra.sh out/shapes decompile main -->
```text
/* WARNING: Removing unreachable block (ram,0x00401271) */
/* WARNING: Removing unreachable block (ram,0x00401283) */

undefined8 main(void)

{
  Circle *pCVar1;
  Rect *this;
  double param1;
  Circle *local_48;
  Rect *local_40;
  int local_2c;

  pCVar1 = operator_new(0x18);
  Circle::Circle(pCVar1,1,DAT_00402020);
  local_48 = pCVar1;
                    /* try { // try from 00401237 to 0040123b has its CatchHandler @ 004012f3 */
  this = operator_new(0x20);
  Rect::Rect(this,2,DAT_00402018,DAT_00402028);
  local_40 = this;
  param1 = (double)total_area((Shape **)&local_48,2);
  printf("total %.1f\n",param1);
  for (local_2c = 0; local_2c < 2; local_2c = local_2c + 1) {
    pCVar1 = (&local_48)[local_2c];
    if (pCVar1 != (Circle *)0x0) {
      (**(code **)(*(long *)pCVar1 + 8))(pCVar1);
    }
  }
  return 0;
}
```

The `0x18` in `operator_new(0x18)` is the size of a `Circle` (24 bytes), and the `0x20` for a `Rect` (32). The allocation size is the quickest way to find the size of a class. The comment `try { ... } CatchHandler` marks code that can **throw**: the C++ exception machinery (`__cxa_throw` and the unwind tables) is outside this chapter and is a reason why C++ binaries look larger.

Other things you will meet and should recognize by name only: **templates** (the compiler writes a separate copy of a function for each type it is used with, so one source function becomes many symbols with long mangled names), the **standard library** (`std::string` and `std::vector` are structures of two or three pointers; their member functions are in the binary, mangled, if the program is not stripped), and **RTTI** (`typeinfo` objects that give a class a name and a base class: Chapter 12).

## 5.12 Ghidra's C notation in one table

| You see | It means |
|---|---|
| `param_1`, `param_2`, ... | the arguments, in register order |
| `local_10`, `local_c` | a variable in the frame at `rbp-0x10`, `rbp-0xc` (a hex offset) |
| `iVar1`, `uVar2`, `lVar3`, `pCVar4` | a value kept in a register, with Ghidra's guess at its type |
| `undefined`, `undefined4`, `undefined8` | "I know the size, nothing else": no evidence for the type |
| `*(int *)(p + 8)` | the `int` at byte offset 8 from `p`: a structure field |
| `p[i]`, `*(p + i)` | element `i` of an array |
| `(code *)p`, `(*p)(x)`, `(**(code **)(*q + 0x10))(q)` | an indirect call: a function pointer or a virtual call |
| `DAT_00402018`, `PTR_...` | a datum in the program with no name; `PTR` is one that holds an address |
| `FUN_00401136` | a function with no name |
| `(int)x`, `(uint)x`, `(char)x` | a widening or narrowing of an integer (`movsx`, `movzx`, or nothing) |
| `x + -1` | `x - 1` |
| `goto LAB_...` | control flow that does not map to `if` and `while` |
| `/* WARNING: ... */` | the decompiler is telling you it did something you should check |
| `CONCAT44(a, b)`, `SUB84(x, 0)` | gluing two 32-bit values into a 64-bit one, and taking a part of one: Ghidra's way of writing register pieces |

## 5.13 Guided exercises

1. **Types from instructions.** Look at the `-O0` disassembly of `widths` again. For each of the five parameters, say its width and its signedness from the instructions that read it (no source), and say what the signature in the decompiler gets right and wrong. Then compile `widths` with `long l` changed to `int l` and see whether the decompiler's output changes.
2. **A structure from offsets.** In the output for `field`, the offsets are `0x4`, `0x8` and `0xd`, with sizes 4, 2 and 1. Write the smallest `struct` declaration that is consistent with that evidence, with the fields in order, and a note of where there must be padding. Then compare it with the `rec_t` of §5.6.
3. **A jump table.** In the `-O1` disassembly of `pick`, the table is at `0x402008`. Read its five 8-byte entries (`objdump -s -j .rodata out/cdemo_o1`) and say which address the call `pick(2)` jumps to and what that code returns.
4. **A virtual call.** In `out/shapes`, `Circle::area` is at `0x4013ca`. Read the vtable of `Circle` (`_ZTV6Circle`, at `0x402058` in this build) and show that the pointer the object holds is `0x402068` and that the slot at offset `0x10` from it holds `0x4013ca`. What is in the first two slots?
5. **Names from the other direction.** Write the mangled name of a function `int Circle::scale(double)` (a non-const member) by analogy with `_ZNK6Circle4areaEv` (the `K` marks a `const` member function; a non-const one has no `K`), then check your answer with `c++filt`.
6. **A pointer's element type.** In the output of `total`, which expression tells you that the array holds 4-byte elements, and how would the expression change if the array held `long`? Confirm by changing `int` to `long` in `total`, building, and decompiling.

## 5.14 Independent challenge

`out/mystery` is a stripped program with three functions. Run it (it prints **229395565455909**, **25**, and **255 0 120**), but do not read `samples/mystery.c`. Find the three functions (from `main`: three calls, each followed by a `printf`), decompile each with Ghidra, and **write the C source** you think each one was, with your own names, including the type of the one structure that is involved. Then test your versions: compile your C, run it on the same inputs as the original, and compare. Explain what each of the three functions is for in one sentence.

The solution (the source, the evidence, and the check) is in `book_002/exercises/solutions/ch05/`; the check script runs the binary against Python models of the three functions.

## 5.15 Documentation exercise

1. In the *System V ABI, AMD64 supplement* (cached at [`reference/manuals/vendor/x86-64-psabi-1.0.pdf`](../../../reference/manuals/vendor/x86-64-psabi-1.0.pdf)) find the table of the sizes and alignments of the basic types. What are the size and alignment of `long`, a pointer, and `long double`? Which of the types in §5.2's table does the table not list?
2. In the same document find the rule that says in which register the first integer argument and the first floating-point argument go, and where a `double` result is returned.
3. In the *Itanium C++ ABI* (the vtable layout section, at itanium-cxx-abi.github.io) find the layout of a vtable: what are the two entries *before* the first virtual function, and why did our `_ZTV6Circle` have its first function pointer at offset `0x10`?

## 5.16 Summary

- A decompiler prints **C as a claim about the instructions**. Check a claim against the assembly whenever a type, a width or a constant matters.
- **Integer types are widths and signedness**, and the machine code shows them through the operand size and the choice of `movsx`/`movzx`, `sar`/`shr`, `jl`/`jb`, `idiv`/`div`. `undefined4` means "no evidence".
- **Pointer arithmetic is scaled** by the element size; the scale in the code (`* 4`, `*8`) is the element size. `p[i]` and `*(p + i)` are one expression.
- A **pointer plus a constant, cast and dereferenced**, is a **structure field**: `*(int *)(p + 8)`. Several offsets from one base is a structure; its layout is the evidence for the type.
- `&&`, `||`, `if`, `while`, `for` and `switch` are **jumps**; a `switch` may be a table of code addresses.
- A string is bytes ending with a 0, and a loop that walks to it is `strlen`.
- C++ adds **mangled names**, a hidden **`this`** (the first argument), **constructors**, **`new`/`delete`** (calls whose size argument is the size of the class) and **virtual calls**: the first 8 bytes of the object are the vtable pointer, and `(**(code **)(*p + N))(p)` is a call to slot `N/8`.

## 5.17 What to carry forward

Chapter 6 is Ghidra itself: the Listing and the Decompiler side by side, and how to **change** what the decompiler shows by renaming, retyping, and defining a structure, so that `*(int *)(param_1 + 4)` becomes `param_1->balance`. You can now read both the left side (assembly) and the right side (C) of that window. Chapter 7 shows what an optimizing compiler does to the C of this chapter, which is why the C that Ghidra shows you at `-O2` often does not look like anything a person wrote.

*Checked:* every listing and output in this chapter is pinned to the programs in this directory by `make prose`; `make test` also checks the claims about the assembly (the widths, the offsets, the jump table, the vtable) and the solutions. The pinned output was produced on Ubuntu 26.04 with GCC 15.2.0 and Ghidra 12.2: another compiler or Ghidra version changes addresses and some of the decompiler's choices, and the tests fail if it does.
