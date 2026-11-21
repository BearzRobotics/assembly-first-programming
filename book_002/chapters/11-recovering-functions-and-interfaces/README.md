# Chapter 11 — Recovering Functions and Interfaces

<!-- diagrams: 6 -->

**Prerequisites:** [Chapter 10](../10-following-data-through-a-program/README.md) (following a value through the calling convention; the answer key `curlkey.py`), [Chapter 4](../04-reading-disassembly/README.md) (the System V calling convention from the callee's side), [Chapter 6](../06-working-in-ghidra/README.md) (Ghidra: functions, signatures, headless scripts) and [Chapter 7](../07-recognizing-compiler-output/README.md) (what compilers produce). The case study is [curl 8.23.0](../../case-study/README.md).

**By the end of this chapter you can:**
- Say **where the functions of a stripped program begin** using five independent clues, and say how good each clue is.
- Recover a function's **prototype** (how many arguments, of what kind, and what comes back) from the callee and from its callers, and know when the guess is only a lower bound.
- Find the **callbacks**: functions that nothing calls and something takes the address of.
- Read a **table of function pointers** out of a stripped, position-independent program, and decode the indirect call that uses it.
- Identify **library functions** in a stripped, statically linked program by signature, and say what that can and cannot do.
- Write down the result as a **header file** and score it against the real one.

A stripped program is a pile of machine code with no table of contents. Chapter 4 found `main`; Chapter 10 followed data *through* functions that were already known by their addresses. This chapter is about the functions themselves: where they start, what they take, what they give back, and which of them are reached in a way that no `call` instruction shows. The method is the one of Chapter 10: every claim is scored against the symbol build of curl, which has the same code at the same addresses.

## 11.1 What the file knows about functions

Nothing, once it is stripped. The **symbol table** is where names and sizes lived; `strip` removes it. What stays are the things the program needs to *run*: the instructions, the data, the dynamic symbols that name its imports, and (usually) the **unwind tables** that a debugger or an exception handler uses to walk the stack. A function is therefore a *convention* you infer, not a record you read: a range of instructions that is entered at the top by a `call` (or through a pointer), that follows the calling convention and that ends in `ret` or in a jump to another function.

```text
   in the source                     in the stripped file
   int  add3(int a, ...)  { ... }    41 b8 ...  89 f8 ...  c3     ( a run of bytes: where does it begin? how many arguments? )
   int  scale(long x, ...) { ... }   48 0f af ...  c3
                                     ^ no name, no size, no prototype, and no gap between the two
```

## 11.2 Where do the functions begin?

Five clues, none perfect. Each one is a fact about how code is *entered*. The script [`funcbounds.py`](funcbounds.py) uses each in turn on the stripped curl and scores the result against the answer key (the function symbols of the symbol build: **1,444** of them in `.text`).

1. **A direct `call` target.** `call 0x4a1b30` can only mean that `0x4a1b30` is a function (or a part of one that behaves like one). The most reliable clue and the most obvious: a function that is called exactly where you can see it.
2. **`endbr64`.** On a modern Ubuntu the compiler plants the CET marker `endbr64` (`f3 0f 1e fa`) at the first instruction of every function that something *might* reach through a pointer: every function with external linkage and every function whose address is taken (Chapter 7 explains the marker). It is **a four-byte signature of a function start**, found by scanning the bytes.
3. **`lea reg, [rip + X]`.** Code that loads the address of a function into a register is *taking its address*: it will be called through that register, or handed to another function as a callback.
4. **A pointer in data.** A table of function pointers (a "vtable", a table of handlers) stores addresses. In a position-independent program those are not in the data itself but in the **relocation entries** that the loader processes at start-up, `R_X86_64_RELATIVE`, which carry the address as their *addend*.
5. **A jump that leaves its function.** A `jmp` whose target is not inside the function it sits in is a **tail call** (the compiler turned `return f(x);` into a jump) or a jump to a **cold fragment** (code the compiler moved out of the hot path). To say "inside the function it sits in" you need function boundaries, and clues 1 to 4 have just given you most of them.

<!-- expect: python3 funcbounds.py | grep -c 'found' => 7 -->
<!-- run: python3 funcbounds.py -->
```text
the answer key: 1444 function symbols in .text (0xdd80-0x8d4ae)
1. direct call targets                     found  1010  right  1010  recall  69.9%  precision 100.0%
2. endbr64 (the CET marker at a function's start) found  1161  right  1160  recall  80.3%  precision  99.9%
3. addresses loaded with lea [rip+X]       found    63  right    63  recall   4.4%  precision 100.0%
4. pointers stored in data (relocations)   found   181  right   181  recall  12.5%  precision 100.0%
1 + 2 + 3 + 4                              found  1381  right  1380  recall  95.6%  precision  99.9%
5. jumps that leave their function         found   158  right   152  recall  10.5%  precision  96.2%
1 + 2 + 3 + 4 + 5                          found  1401  right  1394  recall  96.5%  precision  99.5%
missed by all five: 50: weak stubs of typecheck-gcc.h
extra (not in the key): 0x336f5, 0x54ec0, 0x555c0, 0x5acdd, 0x5ace2, 0x5ad41, 0x5afc1
```

Read the table as a lesson about each clue.

- **Calls alone find 69.9%.** Every function that something calls directly, and *only* those: not one false positive. The rest are reached some other way.
- **`endbr64` alone finds 80.3%.** Its single error is a good story: `endbr64` also appears right after a call to `__sigsetjmp`, because `setjmp` *returns twice* and the second return arrives from an indirect jump. The address `0x5ad41`, in the middle of a function, is not a function start but has the marker.
- **`lea` and pointers are small and exact.** 63 addresses are loaded with `lea`, 181 are stored in relocated data; **every one is a function start**. They are the **callbacks** and the **table entries**: the functions that clues 1 and 2 cannot explain, which the next sections look at.
- **Clues 1 to 4 together find 95.6%.** The union is better than any clue: that is the usual shape of a recovery problem. No clue is reliable alone and the mistakes of different clues are different.
- **Clue 5 adds almost a point of recall, at a price.** 158 jump targets leave their function; 152 of them are function starts (static functions that are only ever *tail-called*, and the cold fragments), and **six are not**: jumps into the middle of a function whose true start was wrong or missing, which the clue treats as a new function. A clue that depends on the answers of the others compounds their errors. With all five: **96.5% of the answer key with 99.5% precision**.
- **The 50 that remain are dead code**: the weak stubs that curl's `typecheck-gcc.h` generates to produce compiler warnings. **Nothing in the program refers to them at all**, so no clue about *reference* can find them: dead code is invisible to every method here.

How does Ghidra's own automatic analysis, with its default settings, do on the same program? Run the listing script of Chapter 6 on the imported program and score its answer the same way:

<!-- expect: python3 funcbounds.py --ghidra | grep -c "Ghidra's automatic" => 1 -->
<!-- run: python3 funcbounds.py --ghidra | grep "Ghidra's automatic" -->
```text
Ghidra's automatic analysis                found  1039  right  1034  recall  71.6%  precision  99.5%
```

Ghidra's default analysis finds **1,039** of the 1,444, **71.6%**, with almost no errors (1,034 right). It also reports more functions in total (1,262: the rest are outside `.text`, the PLT stubs and the like). Notice what that means: **its precision is excellent and its recall is about that of the first clue**. The five clues above, run as a script and unioned, beat it by 25 points. Neither result says Ghidra is bad: a UI and a decompiler need *few wrong* functions much more than they need *every* function, and a wrong function costs the analyst time. What it says is that **an automatic list of functions is a starting point you can improve**: the way to add the missing ones is to look at the callbacks, which is the next-but-one section.

```text
   how a function is ENTERED                  what finds it
   --------------------------------------     ----------------------------------------
   call 0x4a1b30              direct call  --> clue 1: call targets
   (anything that can be reached
    through a pointer)        endbr64      --> clue 2: the CET marker
   lea rdx, [rip+0x2c11]      address taken -> clue 3: lea
   .data.rel.ro slot           table entry --> clue 4: relocations
   jmp 0x4a1b30 (tail call)   a jump       --> clue 5: a jump that leaves its function
   nothing at all             dead code    --> nothing: invisible
```

## 11.3 What does it take, what does it give back?

Once you know where a function begins, the prototype is the next question. The calling convention of Chapter 4 is a *contract* you can read from either end.

**From the callee.** An argument register that the function **reads before it writes** was passed in. The highest one read tells you the *minimum* number of arguments (an argument the function never uses cannot be seen). The **width** of the read says how wide the argument is: `edi` is 32 bits, `rdi` 64. A register that appears **inside `[...]`** is an address: a pointer. `xmm0` to `xmm7` carry floating-point arguments. A read of `[rsp+8]`, `[rsp+16]`, before the function has moved `rsp`, is an argument passed on the stack (the seventh and later).

**From the callers.** Everything the *callee* cannot tell you, the callers can. Look at the instructions after the `call`: if the code reads `al` the function returns a byte (a `char` or `bool`), `eax` a 32-bit integer, `rax` a 64-bit value, `xmm0` a floating-point number; if it reads nothing, the function returns nothing (or the caller ignores its result). Look at the instructions *before* the call: which argument registers were loaded tells you how many arguments the caller believes there are.

The script [`sigguess.py`](sigguess.py) applies these rules mechanically. It scans the instructions in address order (a simplification: a branch can make a register look read-before-written), reports its evidence and **is a tool for checking your own reading, not a replacement for it**. The lab program is [`iface.c`](samples/iface.c): thirteen small functions with different shapes (three `int`s; a `long` and an `int`; a pointer to `const char`; floating-point arguments; seven arguments, one of which goes on the stack; a function pointer; a callback with a context; a table of function pointers). You are given `out/iface`, stripped. Run the guesser over every function, and compare each guess with the source:

<!-- run: python3 sigtable.py -->
```text
function            arguments  result       what the guesser said
add3                right      right        3 args; result int
scale               right      right        2 args; result long
parity              right      right        1 args; result int
first_upper         right      right        1 args; result byte
fill                right      right        3 args; result void
mix                 right      right        3 args; result float
count_neg           right      right        2 args; result int
dist2               right      right        2 args; result int
is_pow2             right      right        1 args; result byte
apply               right      right        2 args; result int
walk                right      right        4 args; result void
sum7                right      right        7 args; result long
run_op              right      right        4 args; result int
13 of 13 argument lists and 13 of 13 results recovered correctly
```

(In these tables `long` means *a 64-bit value*: from the callee alone a `long` and a pointer look the same, and the script counts either as right. `byte` is a `char` or a `bool`.)

All thirteen right, and you should be suspicious of that: the script was *developed* on this program. A guesser tuned on its own test is measuring its author's patience. The honest test is **code the guesser never saw**: fifteen public functions of the stripped curl, with the true prototypes taken from curl's headers.

<!-- run: python3 sigtable.py --curl -->
```text
function            arguments  result       what the guesser said
curl_url            right      right        0 args; result long
curl_url_set        right      right        4 args; result int
curl_url_get        right      right        4 args; result int
curl_url_cleanup    right      right        1 args; result void
curl_easy_init      right      right        0 args; result long
curl_easy_cleanup   right      right        1 args; result void
curl_easy_perform   right      right        1 args; result int
curl_easy_strerror  right      right        1 args; result long
curl_slist_append   right      right        2 args; result long
curl_multi_perform  right      right        2 args; result int
curl_version        right      right        0 args; result long
curl_version_info   WRONG      right        0 args; result long
tool_write_cb       right      right        4 args; result long
tool_progress_cb    right      right        5 args; result int
Curl_http           right      right        2 args; result int
14 of 15 argument lists and 15 of 15 results recovered correctly
```

14 of 15 argument lists and all 15 results. The one miss is what the rules say it should be.

- **`curl_version_info`** takes one argument (an enumeration, `CURLversion stamp`) that the function **ignores**: the source says `(void)stamp;`, and the code reads no argument register before it writes it. The guess says "no arguments". *A lower bound is the best a callee can give.* Only the callers know (each one loads `edi` before the call).

The results needed one more rule to get right, and the rule is a lesson in itself. For `curl_url_cleanup`, which returns nothing, *one* of its 32 callers happens to read `eax` just after the call (a coincidence of register allocation). A guesser that believes any caller says "returns an integer", and is wrong. The rule that fixed it is a **majority**: a result is used if at least *half* of the direct callers read it. Evidence from callers is a vote, not a proof.

Two more shapes defeat the guesser in a way no tuning would fix, and they are the independent challenge of the chapter (§11.11): a function that returns a **structure too large for registers** (the caller passes a hidden pointer in `rdi`, and every other argument shifts by one) and a **variadic function** (the prologue spills *every* argument register to memory whether or not it was used, so a reader who counts reads sees six arguments that are not there).

```text
   the callee's view                         the callers' view
   -------------------------------------     ---------------------------------------------
   edi read before written   -> arg 1,       mov edi, eax ; mov esi, 7 ; call f   -> f has two arguments
        32 bits wide                          (and nothing was loaded into rdx: probably not three)
   [rdi + 8] read             -> arg 1 is   call f ; test eax, eax ; je ...       -> f returns a 32-bit status
        a pointer                             call f ; movsx edi, al              -> f returns a char (or a bool)
   xmm0 read                  -> a float    call f ; (rax never read)             -> void, or the result is ignored
   what is in rax before ret  -> the result
        (but eax is also scratch)             the callee is a lower bound; the callers settle the rest
```

## 11.4 Types from usage: one function, end to end

The function `curl_url_set` of Chapter 10 is a good subject: you met it at a breakpoint (§10.8). Its address in the stripped program is `0x553e0` (Ghidra's `0x1553e0`). What does the *decompiler* make of it before you tell it anything?

<!-- run: ./gh.sh run curl_stripped ReTrySignature 0x1553e0 - 2 -->
```text
undefined8 FUN_001553e0(undefined1 (*param_1) [16],int param_2,byte *param_3,uint param_4)
```

Ghidra's own inference is already good: it found **four parameters**, and it knows the second is a 32-bit integer and the fourth an unsigned 32-bit integer. It calls the third `byte *`: a pointer to bytes. The first it calls `undefined1 (*)[16]`, a pointer to a 16-byte array, which is a poor guess: it knows nothing about what the handle is. It calls the result `undefined8`: it does not know. Compare with what **your own evidence** says. The first instructions of the function, in the stripped program:

<!-- run: objdump -d -M intel --no-show-raw-insn --start-address=0x55408 --stop-address=0x55464 ../../case-study/out/stripped/src/curl | tail -n +7 -->
```text
0000000000055408 <.text+0x47688>:
   55408:	test   rdi,rdi
   5540b:	je     55848 <socket@plt+0x47b08>
   55411:	mov    rbp,rdi
   55414:	mov    r12d,esi
   55417:	mov    r14,rdx
   5541a:	test   rdx,rdx
   5541d:	je     558e0 <socket@plt+0x47ba0>
   55423:	mov    rdi,rdx
   55426:	mov    r13d,ecx
   55429:	call   d870 <strlen@plt>
   5542e:	mov    rbx,rax
   55431:	cmp    rax,0x7a1200
   55437:	ja     55890 <socket@plt+0x47b50>
   5543d:	mov    eax,r13d
   55440:	shr    al,0x7
   55443:	mov    BYTE PTR [rsp],al
   55446:	cmp    r12d,0xa
   5544a:	ja     dd94 <socket@plt+0x54>
   55450:	lea    rdx,[rip+0x4d8f5]        # a2d4c <socket@plt+0x9500c>
   55457:	mov    eax,r12d
   5545a:	movsxd rax,DWORD PTR [rdx+rax*4]
   5545e:	add    rax,rdx
   55461:	notrack jmp rax
```

- **`rdi`, argument 1:** the very first thing the function does with it is `test rdi, rdi; je`: *a null check*. A register that is compared with zero and then kept (`mov rbp, rdi`) is **a pointer**, here a handle.
- **`esi`, argument 2:** copied to `r12d` (32 bits), then `cmp r12d, 0xa; ja` and a **jump table** indexed by it (`movsxd rax, [rdx+rax*4]; add rax, rdx; notrack jmp rax`). A value bounded by 10 that selects one of eleven code paths: **a selector**, an enumeration, here which *part* of the URL to set (the eleven values are the `CURLUPART_...` constants, `CURLUPART_URL` being 0).
- **`rdx`, argument 3:** another null check (`test rdx, rdx; je`), then `mov rdi, rdx; call strlen`: **a pointer to text**. The result of `strlen` is compared with `0x7a1200` (8,000,000): the function refuses text longer than that.
- **`ecx`, argument 4:** copied to `r13d`, and a single bit of it is extracted (`mov eax, r13d; shr al, 7`): **a set of flags**. Chapter 10 printed them: `0x208`, two bits.
- **The result:** the callers compare it with zero (the same pattern as the caller of `Curl_http` in §11.6: `test eax, eax; je`): **a status**, where zero is success.

Tell Ghidra so with the script from Chapter 6, `ReSignature`, which sets a prototype from a C declaration. Here the experiment runs *in memory only* (the helper script is `ReTrySignature`), so you can repeat it with a different declaration:

<!-- run: ./gh.sh run curl_stripped ReTrySignature 0x1553e0 "int curl_url_set(void *handle, int part, char *text, uint flags)" 3 -->
```text
int curl_url_set(void *handle,int part,char *text,uint flags)
```

The signature line now shows your names and types; the body is the same code, and the locals inside pick up what they can from it. This is the working loop of a reverse-engineering session: **guess the prototype, apply it, and see whether the code that uses it gets clearer or stranger**. A wrong prototype makes the callers look wrong, and that is the test.

## 11.5 Callbacks: functions that nothing calls

Some functions are never called by name. A program hands them to a library: *call this when the data arrives*. The tool's `curl_easy_setopt(handle, CURLOPT_WRITEFUNCTION, tool_write_cb)` is such a handoff: there is no `call tool_write_cb` anywhere in the program. The only trace is the instruction that **loads the function's address**: `lea rdx, [rip + 0x...]`. [`addrtaken.py`](addrtaken.py) finds every function that is the target of a `lea` and of no direct call, in the stripped program:

<!-- run: python3 addrtaken.py tool_write_cb tool_read_cb tool_progress_cb Curl_http curl_url_set -->
```text
63 text addresses are loaded with lea [rip+X]; 63 of them are function starts;
61 of those functions are never the target of a direct call: they are only ever reached through a pointer
  tool_write_cb      at 0x13350: direct calls: no; address loaded by config2setopts+0x24b
  tool_read_cb       at 0x12e00: direct calls: no; address loaded by config2setopts+0x281
  tool_progress_cb   at 0x12600: direct calls: no; address loaded by config2setopts+0xb5d
  Curl_http          at 0x744d0: direct calls: no; address loaded by nobody
  curl_url_set       at 0x553e0: direct calls: yes; address loaded by nobody
```

Sixty-one of the sixty-three functions whose address is loaded are never called directly: *callbacks are what `lea` is for*. The three that the case-study plan names are loaded by the **same function**, `config2setopts` (at three different offsets): it is the one that copies the command line's options into libcurl's options, and it is where the tool tells libcurl *which functions to call back*. Look at the other two lines. `curl_url_set` is called directly and its address is never taken: an ordinary function. And `Curl_http`, the request builder of Chapter 10, has **no direct call and no `lea`**: whatever reaches it uses neither clue. §11.6 explains how.

What does Ghidra do with a callback? Its auto-analysis never made a function of `tool_write_cb` (the case study found the same for three functions), because nothing calls it. In Ghidra you create one by hand at the address (`F` in the listing, or a script). The helper script `ReTryCreate` does it in memory and shows the decompiler:

<!-- run: ./gh.sh run curl_stripped ReTryCreate 0x113350 3 -->
```text
0x113350: no function yet; created, 394 bytes
/* WARNING: Type propagation algorithm not settling */
```

The function now exists (Ghidra gives it 394 bytes: the symbol build says 410, `0x19a`; a body that is a few bytes short is a reminder that Ghidra's idea of "where it ends" is also an inference). The *prototype* of a callback is not in the binary at all; it is in the **documentation of the function that takes the callback**. libcurl's manual for `CURLOPT_WRITEFUNCTION` gives it:

<!-- expect: grep -o 'size_t write_callback(char \*ptr' ../../case-study/src/curl-8.23.0/docs/libcurl/opts/CURLOPT_WRITEFUNCTION.md | head -1 => size_t write_callback(char *ptr -->
<!-- run: grep -h 'size_t write_callback' ../../case-study/src/curl-8.23.0/docs/libcurl/opts/CURLOPT_WRITEFUNCTION.md | head -1 -->
```text
size_t write_callback(char *ptr, size_t size, size_t nmemb, void *userdata);
```

Four arguments: a pointer to the data, the size of one item and the number of items (their product is the number of bytes), and the context pointer the caller supplied; the result is the number of bytes handled. The rule to take from it: **the type of a callback is the type its *registrar* expects**. When you find the function that installs it, read *that* function's documentation, and the recovered callback gets its prototype from there rather than from your guessing.

## 11.6 A table of function pointers

Some functions are reached through a *table*. curl has one entry for each protocol it speaks (`http`, `file`, ...), and each entry points to a second table of the functions that implement the protocol's operations: connect, send the request, finish, and so on. That is a **vtable** in all but name: C's way of writing the same thing a C++ class does. The function `Curl_http` is the `do_it` slot of the HTTP table. The tools of this chapter recover the whole structure from the stripped file with no help from the symbol build:

1. **Find the name field.** A scheme table starts with a pointer to the scheme's name. `ptrtable.py find` looks for the string `"http"` in `.rodata` and for every data slot whose relocation points at it:

<!-- run: python3 ptrtable.py find http -->
```text
the string 'http' is at 0x8f0fb; data slots that point at it:
  slot 0xb8180 (.data.rel.ro); the next slot holds 0x8f100  .rodata: 'https'
  slot 0xb96a0 (.data.rel.ro); the next slot holds 0x8fbf4  .rodata: 'HTTP and HTTPS protocol'
  slot 0xb9c10 (.data.rel.ro); the next slot holds 0xbee00  .bss: proto_http
  slot 0xbd158 (.data.rel.ro); the next slot holds 0
  slot 0xbd740 (.data.rel.ro); the next slot holds 0xbd460  .data.rel.ro: Curl_protocol_http
```

   Five slots point at the string `http`, and the *next* slot tells them apart: in one it is the string `https` (a list of names), in one a description (`HTTP and HTTPS protocol`), in one a pointer to a variable in `.bss`, in one `NULL`, and in **one a pointer to another table in `.data.rel.ro`**: the slot at `0xbd740`. That is the entry for `http`.

2. **Read the entry.** Its five 8-byte slots:

<!-- run: python3 ptrtable.py dump 0xbd740 5 -->
```text
  [ 0] +0x00  0x8f0fb  .rodata: 'http'
  [ 1] +0x08  0xbd460  .data.rel.ro: Curl_protocol_http
  [ 2] +0x10  1
  [ 3] +0x18  1
  [ 4] +0x20  0x5000012080
```

   Slot 0 is the name. Slot 1 is a pointer to a table of functions, in the same read-only data section. Slots 2 and 3 hold the small integers `1` and `1` (protocol and family bits, `CURLPROTO_HTTP`). Slot 4 packs **two fields in one word**: `0x5000012080` is a 32-bit flags field `0x12080` and, above it, a 16-bit default port `0x50`, which is **80**. (The structure is 40 bytes: the compiler packed the 4-byte field and the 2-byte field into one slot and padded the last two bytes.)

3. **Read the table it points to.** The second slot points at `0xbd460`. It holds 17 pointer-sized slots:

<!-- run: python3 ptrtable.py dump 0xbd460 17 -->
```text
  [ 0] +0x00  0x71bf0  text: Curl_http_setup_conn
  [ 1] +0x08  0x744d0  text: Curl_http
  [ 2] +0x10  0x76390  text: Curl_http_done
  [ 3] +0x18  NULL
  [ 4] +0x20  NULL
  [ 5] +0x28  NULL
  [ 6] +0x30  NULL
  [ 7] +0x38  NULL
  [ 8] +0x40  0x724b0  text: Curl_http_doing_pollset
  [ 9] +0x48  NULL
  [10] +0x50  0x72a80  text: Curl_http_perform_pollset
  [11] +0x58  NULL
  [12] +0x60  0x78550  text: Curl_http_write_resp
  [13] +0x68  0x77f80  text: Curl_http_write_resp_hd
  [14] +0x70  NULL
  [15] +0x78  NULL
  [16] +0x80  0x71d50  text: Curl_http_follow
```

   Eight of the 17 are functions; nine are `NULL`: HTTP does not need them (the `file` protocol will fill different slots). The names on the right come from the symbol build; in the stripped program you would see `FUN_...` and you would **name the slots from what the functions do**: slot 1 is the one that *sends the request* (it contains the strings `GET`, `Host: ` and the `sendto`), so call it `do_it`, `send_request`, or whatever you like. The *order* of the slots is what the binary fixes; the *names* are yours.

```text
   Curl_scheme_http (40 bytes, .data.rel.ro)            Curl_protocol_http (136 bytes = 17 slots)
   +----------------------------------+                 +--------------------------------------+
   | +0x00 name     -> "http"         |                 | [ 0] setup_connection -> a function  |
   | +0x08 run      ---------------------------------->  | [ 1] do_it            -> Curl_http   |
   | +0x10 protocol = 1               |                 | [ 2] done             -> a function  |
   | +0x18 family   = 1               |                 | [ 3] .. [ 7]          NULL           |
   | +0x20 flags    = 0x12080         |                 | [ 8] doing_pollset    -> a function  |
   | +0x24 defport  = 80              |                 | [ 9]                  NULL           |
   +----------------------------------+                 | [10] perform_pollset  -> a function  |
                                                         | [11]                  NULL           |
   the transfer state machine finds it through:          | [12] write_resp, [13] write_resp_hd  |
   data->conn->scheme->run->do_it                        | [14], [15]            NULL           |
                                                         | [16] follow           -> a function  |
                                                         +--------------------------------------+
```

4. **Find the call.** A table is only half the story: where is it *used*? The state machine of Chapter 10's trace (`multi_runsingle`) called `Curl_http` at `multi_runsingle + 0x708` through a **register**, not through a memory operand. Look at the instructions before that call:

<!-- run: objdump -d -M intel --no-show-raw-insn --start-address=0x3b0b0 --stop-address=0x3b0d8 ../../case-study/out/stripped/src/curl | tail -n +7 -->
```text
000000000003b0b0 <.text+0x2d330>:
   3b0b0:	mov    rax,QWORD PTR [rbx+0x10]
   3b0b4:	mov    BYTE PTR [rsp+0x1b],0x0
   3b0b9:	mov    rax,QWORD PTR [rax+0x40]
   3b0bd:	mov    rax,QWORD PTR [rax+0x8]
   3b0c1:	mov    rax,QWORD PTR [rax+0x8]
   3b0c5:	test   rax,rax
   3b0c8:	je     3b870 <socket@plt+0x2db30>
   3b0ce:	lea    rsi,[rsp+0x1b]
   3b0d3:	mov    rdi,rbx
   3b0d6:	call   rax
```

   Read it from the bottom. The call is `call rax`, with `rdi = rbx` (the transfer, the first argument) and `rsi` = the address of a one-byte flag at `[rsp+0x1b]` (the second argument: a `bool *`). Above it, `test rax, rax; je` skips the call if the pointer is `NULL`, which is how an optional slot works. And `rax` is loaded by a **chain of four loads**: `[rbx+0x10]` (the transfer's `conn`), `[+0x40]` (the connection's `scheme`), `[+0x8]` (the scheme's `run`), and `[+0x8]` again (the table's slot 1). The offsets *are* the structure: `0x10`, `0x40`, `0x8`, `0x8`. That is a path through four structures, written as plain arithmetic.

   The symbol build has debug information, which gives the offsets directly:

<!-- run: gdb -batch -ex 'set debuginfod enabled off' -ex 'ptype /o struct connectdata' ../../case-study/out/sym/src/curl 2>&1 | grep -E '^/\* +64 +\|' -->
```text
/*     64      |       8 */    const struct Curl_scheme *scheme;
```

   Offset 64 is `0x40`: `scheme`. (The same command on `struct Curl_easy` gives `conn` at offset 16, `0x10`, and `struct Curl_scheme` has `run` at 8.) **A chain of loads is a path through structures; the offsets are the evidence for their layout** (Chapter 12).

```text
   rbx   (the transfer, the first argument of the function this code is in)
    |
    +--[+0x10]-->  conn      a connection  (struct connectdata)
                    |
                    +--[+0x40]-->  scheme    (struct Curl_scheme, 40 bytes)
                                    |
                                    +--[+0x08]-->  run      (struct Curl_protocol, 17 slots)
                                                    |
                                                    +--[+0x08]-->  do_it  =  Curl_http
   call rax        with   rdi = rbx   and   rsi = the address of a one-byte flag
```

The second kind of indirect call in a stripped program is the one that uses the *table directly* as a memory operand: `call QWORD PTR [reg+0x8]`. `ptrtable.py callers 8` lists them, and the first thing it shows is that the offset `0x8` is not specific to this table (the first four of the thirteen): thirteen call sites use it, in functions that have nothing to do with each other (a hash table, the MD5 and HMAC code, a netrc parser...).

<!-- run: python3 ptrtable.py callers 8 | head -4 -->
```text
13 call sites of the form  call [reg+0x8]:
  0x2e756  in hash_elem_clear_ptr
  0x30e77  in readback_part
  0x3eee2  in netrc_scan_literal
```

The lesson is the one of the previous sections: **an offset alone does not identify a table**. What identifies it is the *chain*: where the pointer to the table came from.

## 11.7 Library code in a stripped program

curl is linked **dynamically** against the C library, so every library call goes through the import table and carries its name. Many programs are **statically linked**: the library's code is *inside the file*, without names, next to the program's own code. The lab pair [`static_a`](samples/static_a.c) (a reference with symbols) and [`static_b`](samples/static_b.c) (a different program, stripped) were both linked with the same C library. `static_b` is a 743,696-byte file, and most of it is the library's. Which functions are *the library's*, and which are the author's?

A **signature** answers it. The library's code is the same in every program that links it: the same instructions, differing only in **values that depend on where things were placed** (the target of a call, the address of a variable). Replace those values by a placeholder, hash the rest, and a library function has the same signature in any program. This is what IDA's FLIRT and Ghidra's **Function ID** do. [`sigmatch.py`](sigmatch.py) is a small version of the idea: it takes the reference, builds a signature for each of its functions, finds the functions of the target by the clues of §11.2, and matches:

```text
   reference (has symbols)                          target (stripped)
   -----------------------                          ------------------
   cut into functions at its symbols                cut into functions at the clues of 11.2
          |                                                    |
   mask what depends on WHERE it was linked:        mask exactly the same things
   targets of calls and jumps that leave the
   function, [rip+X], immediates that are
   addresses of the program                                    |
          |                                                    |
   hash each function  ---->  table of signatures  <----  hash each function
                                      |
                  equal hash   =>   the target function gets the reference's name
```

<!-- run: python3 sigmatch.py out/static_a_key out/static_b out/static_b_key -->
```text
reference: 1330 functions with symbols, 903 distinct signatures of 6+ instructions
target:    1083 function candidates found without symbols
matched:   882 candidates carry a reference signature (179 of them could be more than one reference function)
scored against the target's own symbols: 882 of 882 matches have the right name
           the reference also has 1017 of the 1083 candidates by name; 882 of those were matched
           main: not matched (this program's own code: the reference cannot know it)
```

The target has 1,083 candidate functions found without symbols; **882** of them carry the signature of a reference function, and **all 882 are right** (scored against the target's own symbols). The 201 that do not match fall into three groups. **66** are not in the reference at all (the library functions that only the target uses, `strdup` and `atoi` among them, and the program's own `main`): the approach can only identify what it has *seen*. **107** are in the reference but have fewer than six instructions, which the script refuses to match (below). **28** are long enough and still do not match; I did not chase each one, but the likely causes are a function the clues cut in the wrong place and address-dependent bytes that the masking does not know about. A bigger reference (a signature database for the whole library) finds more.

**What about Ghidra's Function ID?** The mechanism exists in the public release: databases of signatures, loaded by the *Function ID* analyzer. What does the release ship?

<!-- expect: ls "${GHIDRA_INSTALL_DIR:-/stuff/tools/ghidra}"/Ghidra/Features/FunctionID/data | grep -c fidbf => 10 -->
<!-- run: ls "${GHIDRA_INSTALL_DIR:-/stuff/tools/ghidra}"/Ghidra/Features/FunctionID/data | grep fidbf -->
```text
vs2012_x64.fidbf
vs2012_x86.fidbf
vs2015_x64.fidbf
vs2015_x86.fidbf
vs2017_x64.fidbf
vs2017_x86.fidbf
vs2019_x64.fidbf
vs2019_x86.fidbf
vsOlder_x64.fidbf
vsOlder_x86.fidbf
```

Ten databases, **all of them for Microsoft's Visual Studio runtime libraries** (2012, 2015, 2017, 2019 and older, 32- and 64-bit). Nothing for glibc, musl or any other Linux library. To identify `glibc` functions in Ghidra you build your own database from a reference: the same directory holds `building_fid.txt`, which says how. This chapter's script is the same idea in a hundred lines, and the experiment above is what tells you what to expect. Two limits to keep in mind. A signature matches only **the same compiler output**: the same library built with different flags or a different version has different signatures (that is why the reference must be the *same* library, and the file's version strings are worth reading first). And **short functions are ambiguous**: 179 of the 882 matches could be more than one reference function, because many tiny functions are `ret` or `xor eax, eax; ret`; the script therefore ignores any function of fewer than six instructions.

## 11.8 Writing it down: a header

The deliverable of an interface recovery is not a pile of notes. It is a **header file**: declarations that a compiler can read, with the *evidence* next to each one. [`recovered.h`](recovered.h) holds what this chapter and Chapter 10 recovered: the URL parser, the error-text function, the three callbacks, the request builder and the protocol table, each with a comment citing the clue. Two rules for writing one: **use only types the evidence supports** (`void *` for "a pointer to something I have not worked out", `int` for "a 32-bit status"), and **name things for what they do**, not for what you suspect the author called them.

Then score it, as Chapter 10 did for the model of `recfilter`. [`compare_header.py`](compare_header.py) compares each recovered declaration with curl's own header by **kind**: the number of arguments and, for each argument and for the result, whether it is a pointer, a 32-bit integer (any `int`, `unsigned` or enumeration), a 64-bit integer, a byte or floating point. Names, `const` and the exact structure types are *exactly the things a binary does not keep*, so the comparison ignores them:

<!-- run: python3 compare_header.py -->
```text
function             arguments (recovered | real)                   result             verdict
curl_url_set         pointer,32-bit,pointer,32-bit| pointer,32-bit,pointer,32-bit  32-bit|32-bit     same
curl_easy_strerror   32-bit                 | 32-bit                 pointer|pointer    same
tool_write_cb        pointer,64-bit,64-bit,pointer| pointer,64-bit,64-bit,pointer  64-bit|64-bit     same
tool_read_cb         pointer,64-bit,64-bit,pointer| pointer,64-bit,64-bit,pointer  64-bit|64-bit     same
tool_progress_cb     pointer,64-bit,64-bit,64-bit,64-bit| pointer,64-bit,64-bit,64-bit,64-bit  32-bit|32-bit     same
Curl_http            pointer,pointer        | pointer,pointer         32-bit|32-bit     same
6 of 6 recovered prototypes have the same kinds as curl's own
slots: the real struct has 17, recovered.h has 17
  slot  0  recovered setup_connection       real setup_connection       same kinds
  slot  1  recovered do_it                  real do_it                  same kinds
  slot  2  recovered done                   real done                   same kinds
  slot  8  recovered doing_pollset          real doing_pollset          same kinds
  slot 10  recovered perform_pollset        real perform_pollset        same kinds
  slot 12  recovered write_response         real write_resp             same kinds
  slot 13  recovered write_response_header  real write_resp_hd          same kinds
  slot 16  recovered follow                 real follow                 same kinds
8 of 8 recovered slots have the same argument and result kinds as the real field in the same position
```

All six recovered prototypes agree with curl's own in the number and kind of every argument and in the kind of the result. And the table: 17 slots, 8 of them functions, each of the 8 in the same position and with the same argument and result kinds as the real field. (The two names that differ, `write_response` and `write_resp`, are the point of the second rule: the *meaning* was recovered, and the author's abbreviation was not, and could not have been.)

## 11.9 What a prototype recovery cannot give you

- **Names.** Argument names, field names, the author's abbreviations. Everything on the left of a colon in a header is gone.
- **`const`, and exact types.** A `const char *` and a `char *` are the same bytes. An enumeration is an `int`.
- **Arguments the function ignores.** `curl_version_info` showed it. The callers know; the callee does not.
- **Large structures returned by value, and variadic functions.** Both change the shape of the interface in ways that look like something else (§11.11).
- **Which of two prototypes is the real one.** Two functions can have the same machine code and different declarations (a `long` and a pointer, an `int` and an enumeration). The *use* decides, and sometimes nothing does.

## 11.10 Guided exercises

Each has a solution in [`../../exercises/solutions/ch11/`](../../exercises/solutions/ch11/), and `check_ch11.py` re-derives every answer.

1. **Two clues.** Which of the five clues of §11.2 finds `tool_write_cb`, `Curl_http_done` and `curl_url_set`? Use the scripts: for each function say which clues cover it (clue 1 only? 2? 3? 4? 5?), and explain which of the three needs which.
2. **The `file` protocol.** Find the scheme entry for `"file"` with `ptrtable.py find file`. Which table does its second slot point to, how many slots does that table have, and which slots are filled? Compare the filled slots with the HTTP table: in which position does the `do_it` of `file` sit?
3. **Count the calls.** How many `call` instructions target `curl_url_set` in the stripped program, and which functions contain them? Is any of them reached through a pointer?
4. **Decode the chain.** In `multi_runsingle` the call site of §11.6 loads `rax` through `[rbx+0x10]`, `[+0x40]`, `[+0x8]`, `[+0x8]`. Using `gdb`'s `ptype /o` on the symbol build, name the *field* at each step, and say what each step's structure is.
5. **A prototype from the callers.** Recover the prototype of `Curl_http_done` (slot 2 of the HTTP table: the call is `call [reg+0x10]`) from its code and its caller. How many arguments? Of what kind? What does it return? Check yourself with `compare_header.py`'s method against `lib/protocol.h`.
6. **The other way round.** Run `sigmatch.py` with the reference and the target swapped (`static_b_key` as the reference, `static_a` stripped as the target). Do the numbers match the first run? What would explain the differences?

## 11.11 Independent challenge

[`samples/challenge.c`](samples/challenge.c) has six functions; you get `out/challenge`, stripped. Write a **header** with the six prototypes and the evidence for each, in `recovered_challenge.h`. Two of the six are shaped to defeat the rules of §11.3: one returns a structure **by value** that does not fit in `rax:rdx`, and one is **variadic**. Hints: *the System V ABI says what happens to a returned structure larger than 16 bytes* (the first argument register is then a pointer, and the function returns that pointer in `rax`), and a variadic function's prologue **spills all six integer argument registers and, if `al` is non-zero, the eight vector registers**, to build the structure that `va_start` reads. Run `sigguess.py` on each of the six, **argue with it**, and then check yours against the source. The score: the number of arguments, their kinds, and the result's kind, six functions.

## 11.12 Documentation exercise

In the **System V AMD64 ABI** (the supplement for x86-64: *Parameter Passing*, the classification of aggregates), find the rule for a function that returns a structure larger than 16 bytes, and the rule for what `al` holds when a variadic function is called. Then **verify them by experiment**: compile a function that returns a 24-byte structure and one that calls `printf` with a floating-point argument, read the assembly, and record what you see in the first instruction of the first and just before the `call` of the second.

## 11.13 Summary

- A stripped program has no functions, only code that is entered. **Five clues** find the entries: direct calls, the `endbr64` marker, `lea` loads, pointers in data and jumps that leave a function; **no clue is reliable alone, and their union found 96.5%** of curl's functions. Dead code is invisible to all of them.
- A prototype is a *contract* readable from both ends: the callee gives a **lower bound** on the arguments and their widths; the **callers** settle the result and the arguments the callee ignores.
- **Callbacks** are the functions that something takes the address of and nothing calls. A function that Ghidra did not create can be created by hand at the address `lea` loads; its prototype comes from the documentation of the function that registers it.
- A **table of function pointers** in a PIE file lives in relocations; the call that uses it is a **chain of loads** whose offsets are the layout of the structures on the way.
- **Library code** in a static program can be identified by signature: replace what depends on the address, hash the rest. It identifies what it has *seen*; Ghidra's own databases cover only the Microsoft runtime.
- The deliverable is a **header** with evidence, scored against the real one **by kind**: names are the part of a prototype a binary cannot keep.

## 11.14 What to carry forward

- [Chapter 12](../12-reconstructing-data-structures/README.md) uses the same chain-of-loads reading to recover **structures**: the offsets of §11.6 are the first fields of `Curl_easy`, `connectdata` and `Curl_scheme`.
- The scripts of this chapter ([`funcbounds.py`](funcbounds.py), [`sigguess.py`](sigguess.py), [`addrtaken.py`](addrtaken.py), [`ptrtable.py`](ptrtable.py), [`sigmatch.py`](sigmatch.py)) all read the *stripped* program and use the symbol build only to put names on addresses: the answer key stays an answer key.
- When you meet an unfamiliar stripped program, the first things to run are the five clues of §11.2, then `lea`, then the tables: in an hour you will have most of its functions and its callbacks.
