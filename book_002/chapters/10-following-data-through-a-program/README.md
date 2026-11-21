# Chapter 10 — Following Data Through a Program

<!-- diagrams: 6 -->

**Prerequisites:** [Chapter 4](../04-reading-disassembly/README.md) (reading a function, the calling convention from the callee's side, finding `main`), [Chapter 6](../06-working-in-ghidra/README.md) (cross-references and renaming in Ghidra) and [Book 1, Chapter 22](../../../book_001/chapters/22-debugging/README.md) (breakpoints and watchpoints). The running case study is [curl 8.23.0](../../case-study/README.md).

**By the end of this chapter you can:**
- Name the **source**, the **path** and the **sink** of a piece of data, and say which of the three a given instruction belongs to.
- Find where a program's input enters, even when the program is stripped, from its imports and its system calls.
- Follow a value from function to function by reading the **registers the calling convention uses**, with a debugger and by hand.
- Tell a **buffer** from a **pointer into a buffer**, work out a buffer's **size**, and say whether it lives on the **stack**, the **heap** or in the **file**.
- Use a **hardware watchpoint** to ask the program who reads or writes one byte, and read the answer.
- Recognize the small **transformations** programs apply to data (case folding, decimal and hexadecimal parsing, hash loops, table lookups) and write them down as a model that you can test.
- Recover a **table** from a stripped binary without running it.

Chapter 4 taught you to read one function. Real questions are about **data**: *where does this number come from? what happens to the text I typed? what decides whether the program accepts it?* A function is a good place to stop reading, but a bad place to stop asking. This chapter gives you a method for following one piece of data from the place it enters the program to the place it matters, and it applies the method twice: to a small program written for the purpose, where the answer key is the source, and to curl, where you will have to ask the symbol build.

## 10.1 Source, path, sink

```text
   SOURCE                    PATH                                              SINK
   where the bytes enter     where they are copied, parsed, checked, combined  where they are consumed

   argv, environment         buffer --> parse --> compare --> compute   -->    a branch (accept or reject)
   a file, standard input                (text      (a limit)   (a sum, a       a size passed to a copy
   a network socket                       to number)             hash)          a string printed or sent
                                                                                an exit status
   a library call that       ordinary instructions: mov, lea, add, call        a system call: write, sendto
   returns data: fgets, recv                                                   or an indirect jump
```

Three questions organize everything that follows.

1. **Source.** Where does the data enter? Every byte a program works on came from somewhere: its arguments and environment, a file, a terminal, a socket, a constant in its own file, a random number. Finding the source tells you what the attacker, the user or the file format controls.
2. **Path.** What happens to it on the way? Data is **copied** (a new place, maybe a new size), **parsed** (text becomes a number), **checked** (compared with a limit) and **combined** (summed, hashed, indexed). Each step is a function or a few instructions you already know how to read.
3. **Sink.** Where does it matter? The interesting sinks are **decisions** (a conditional jump that depends on the data), **sizes** (a length passed to a copy or an allocation), **indexes** (an offset into a table) and **output** (a `write`, a `sendto`, an exit status).

The rest of the chapter is the practice of answering these three questions with the tools of Chapters 4 and 6, plus one new tool, the hardware watchpoint.

## 10.2 Where input enters

A program's input arrives in a handful of ways. Each has a library function that brings it in and a system call underneath, and **both survive stripping**: the names of the *imports* are in the dynamic symbol table, and the system calls are visible to `strace`, whatever the program's own functions are called.

| Source | Library function (the import) | System call underneath |
|---|---|---|
| command-line arguments | none: `main(argc, argv)` receives them; they sit on the initial stack ([Book 1, Chapter 10](../../../book_001/chapters/10-input/README.md)) | `execve` put them there |
| environment variables | `getenv`, `environ` | none |
| standard input, a terminal | `fgets`, `scanf`, `getchar`, `read` | `read` |
| a file | `fopen` + `fread`/`fgets`, `open` + `read` | `openat`, `read` |
| a network socket | `recv`, `read`, `getaddrinfo` (a name looked up) | `socket`, `connect`, `recvfrom`, `read` |

The first lab program, [`recfilter`](samples/recfilter.c), reads records from standard input. Its source is the answer key; **do not read it yet**. The Makefile builds two files from it: `out/recfilter`, stripped, which is what you are given, and `out/recfilter_key`, with names, which you open only to check your work. Run it:

<!-- run: ./out/recfilter < samples/records.txt; echo "exit status $?" -->
```text
OK BOLT 22 10bcbb7a
OK WASHER 37 59fcec6a
REJECT bad quantity
REJECT bad code
OK SPROCKET-WITH-A 10 83ee705b
REJECT too few fields
exit status 3
```

Six lines in, six lines out; four records are accepted or rejected for reasons you will find out. The **source** is easy to find without reading a single instruction: look at what the program imports.

<!-- run: nm -D --undefined-only out/recfilter -->
```text
                 U fgets@GLIBC_2.2.5
                 w __gmon_start__
                 U __libc_start_main@GLIBC_2.34
                 U __printf_chk@GLIBC_2.3.4
                 U puts@GLIBC_2.2.5
```

`fgets` is the only input function (`puts` and `__printf_chk` are output; `__libc_start_main` starts `main`; `__gmon_start__` is a weak leftover of the toolchain). So everything the program ever works on came through one call to `fgets`, and the *callers* of `fgets` are where to start. curl is the same exercise at a larger scale. It imports many more functions, and the ones that bring data in are easy to pick out:

<!-- expect: nm -D --undefined-only ../../case-study/out/stripped/src/curl | grep -cwE 'read|recv|fread|fgets|getenv|getaddrinfo|fopen|open|socket|connect' => 10 -->
<!-- run: nm -D --undefined-only ../../case-study/out/stripped/src/curl | grep -wE 'read|recv|fread|fgets|getenv|getaddrinfo|fopen|open|socket|connect' -->
```text
                 U connect@GLIBC_2.2.5
                 U fgets@GLIBC_2.2.5
                 U fopen@GLIBC_2.2.5
                 U fread@GLIBC_2.2.5
                 U getaddrinfo@GLIBC_2.2.5
                 U getenv@GLIBC_2.2.5
                 U open@GLIBC_2.2.5
                 U read@GLIBC_2.2.5
                 U recv@GLIBC_2.2.5
                 U socket@GLIBC_2.2.5
```

Ten functions, covering every row of the table: curl reads files (`fopen`, `fread`, `open`, `read`), the environment (`getenv`), the network (`getaddrinfo`, `socket`, `connect`, `recv`) and its configuration files line by line (`fgets`: in the source it is `src/tool_parsecfg.c`, the reader of `-K` files and `.curlrc`). The imports tell you *which doors exist*. `strace` tells you which one a given run uses. Fetching a local file:

<!-- run: strace -e trace=openat,read -s 30 ../../case-study/out/stripped/src/curl -s file:///tmp/book2-ch9/hello.txt 2>&1 | grep -E 'hello.txt|^read\(4' -->
```text
openat(AT_FDCWD, "/tmp/book2-ch9/hello.txt", O_RDONLY) = 4
read(4, "hello from the case study\n", 26) = 26
read(4, "", 0)                          = 0
```

The file was opened with `openat` (descriptor 4), the first `read` returned its 26 bytes, the second returned nothing (end of file), and the bytes went straight to the terminal. In §10.8 we follow the *other* thing that entered the program, the URL on the command line.

## 10.3 Lab 1: reading `recfilter`

The source is a one-way street from `fgets` to `printf`. Here is its shape, written after the investigation; you will reach it step by step.

```text
   standard input
        |
   fgets(line, 128, stdin)            in main:   line[128] is a stack buffer
        |
   handle_line(line)                  splits `line` IN PLACE into three words (word[0..2] point INTO line)
        |
        +--> copy_name(rec.name, word[0], 16)     a COPY: upper-cased, at most 15 characters, always terminated
        +--> parse_qty(word[1], &rec.qty)         a PARSE: decimal text -> int, returns 1 or 0
        +--> parse_code(word[2], &rec.code)       a PARSE: hexadecimal text -> unsigned, returns 1 or 0
        |
   checks:  1 <= qty <= 99      code != 0         the DECISIONS: three branches decide accept or reject
        |
   printf("OK %s %d %08x", rec.name, qty*3+1, checksum(&rec))      the SINK: output
```

**Step 1: the buffer that receives the input.** `main` is where the source is, so look at `main`. Chapter 4 showed how to find it in a stripped program (`__libc_start_main`'s first argument); here it is the function at `0x4013f7`:

<!-- run: objdump -d -M intel --no-show-raw-insn --start-address=0x4013f7 --stop-address=0x40143e out/recfilter | tail -n +7 -->
```text
00000000004013f7 <.text+0x377>:
  4013f7:	push   rbp
  4013f8:	push   rbx
  4013f9:	sub    rsp,0x88
  401400:	mov    ebx,0x0
  401405:	mov    rbp,rsp
  401408:	jmp    401418 <__printf_chk@plt+0x3c8>
  40140a:	mov    rdi,rbp
  40140d:	call   4012cd <__printf_chk@plt+0x27d>
  401412:	cmp    eax,0x1
  401415:	adc    ebx,0x0
  401418:	mov    rdx,QWORD PTR [rip+0x2c11]        # 404030 <stdin@GLIBC_2.2.5>
  40141f:	mov    esi,0x80
  401424:	mov    rdi,rbp
  401427:	call   401040 <fgets@plt>
  40142c:	test   rax,rax
  40142f:	jne    40140a <__printf_chk@plt+0x3ba>
  401431:	mov    eax,ebx
  401433:	add    rsp,0x88
  40143a:	pop    rbx
  40143b:	pop    rbp
  40143c:	ret
```

Read the `fgets` call (the instructions just above `call fgets@plt`) with the calling convention in mind: the arguments of `fgets(char *s, int size, FILE *stream)` are `rdi`, `esi`, `rdx`. `rdx` is loaded from `stdin`, the standard C library's variable (the `# 404030 <stdin@GLIBC_2.2.5>` comment): the **stream**. `esi` is `0x80`: the **size**, 128 bytes. `rdi` is `rbp`, and `rbp` was set to `rsp` at the top (`mov rbp,rsp`): the **destination** is the bottom of the frame, and the frame is `sub rsp,0x88` bytes (136), 128 of which are this buffer. You have just recovered, from three instructions, that the program has a 128-byte stack buffer named something like `line`, that `fgets` fills it, and that its address is passed to the function at `0x4012cd` on every iteration of the loop. That function is next.

<!-- expect: objdump -d -M intel --no-show-raw-insn out/recfilter | grep -c 'mov    esi,0x80' => 1 -->

```text
   main's frame                                   handle_line's frame
   (sub rsp, 0x88, plus two saved registers)      (sub rsp, 0x40, plus one saved register)

   high addresses                                 high addresses
   +----------------------+                       +----------------------+
   | return address       |                       | return address       |
   | saved rbx, rbp       |                       | saved rbx            |
   +----------------------+  <- rsp + 0x88        +----------------------+  <- rsp + 0x40
   |                      |                       | word[2]   rsp + 0x30 |
   | line[128]            |                       | word[1]   rsp + 0x28 |   three pointers INTO line
   | (rsp .. rsp + 0x7f)  |                       | word[0]   rsp + 0x20 |
   |                      |                       +----------------------+
   +----------------------+  <- rsp = rbp         | code      rsp + 0x14 |   the struct rec: 24 bytes
   low addresses                                  | qty       rsp + 0x10 |
                                                  | name[16]  rsp + 0x00 |
                                                  +----------------------+
                                                  low addresses
```

**Step 2: the function that receives it.** `handle_line` (`0x4012cd`) takes the address in `rdi` and never copies the line. It walks `rdi` along the bytes (`add rdi,1`), writes a zero over each space (`mov BYTE PTR [rdi],0`) and stores the address of each word's first byte in a three-slot array at `rsp+0x20`, `rsp+0x28`, `rsp+0x30` (`mov QWORD PTR [rcx],rdi`, with `rcx` advancing by 8). That is the first idea of this chapter: **a pointer is not a copy**. `word[0]`, `word[1]` and `word[2]` are three pointers *into* `line`; the text of the second word still lives inside the 128-byte buffer, and the zero bytes the function wrote are what make each pointer look like a separate string. Anything that later changes `line` changes the words.

**Step 3: the three helpers.** Near the end of `handle_line` there are three calls. Read what the code does *before* each call to learn what the arguments are:

- `lea rdi,[rsp]` (the call to `0x40121b`): `rdi` = the address of the struct; `mov edx,0x10`: the third argument is **16**; `mov rsi,[rsp+0x20]`: the second argument is `word[0]`. So this function copies text from `word[0]` into a **16-byte buffer** at the start of the struct. The `16` is the buffer's size. Read the function itself (it is small):

<!-- run: objdump -d -M intel --no-show-raw-insn --start-address=0x40121b --stop-address=0x401272 out/recfilter | tail -n +7 -->
```text
000000000040121b <.text+0x19b>:
  40121b:	cmp    edx,0x1
  40121e:	jbe    401272 <__printf_chk@plt+0x222>
  401220:	lea    r10d,[rdx-0x1]
  401224:	mov    edx,0x0
  401229:	nop
  40122a:	data16 cs nop WORD PTR [rax+rax*1+0x0]
  401235:	data16 cs nop WORD PTR [rax+rax*1+0x0]
  401240:	mov    r9d,edx
  401243:	movzx  eax,BYTE PTR [rsi+rdx*1]
  401247:	test   al,al
  401249:	je     401269 <__printf_chk@plt+0x219>
  40124b:	lea    r8d,[rax-0x61]
  40124f:	lea    ecx,[rax-0x20]
  401252:	cmp    r8b,0x1a
  401256:	cmovb  eax,ecx
  401259:	mov    BYTE PTR [rdi+rdx*1],al
  40125c:	add    rdx,0x1
  401260:	cmp    rdx,r10
  401263:	jne    401240 <__printf_chk@plt+0x1f0>
  401265:	add    r9d,0x1
  401269:	mov    r9d,r9d
  40126c:	mov    BYTE PTR [rdi+r9*1],0x0
  401271:	ret
```

  The loop condition is `cmp rdx,r10` with `r10 = n - 1` (`lea r10d,[rdx-1]`): it copies at most **15** bytes and then writes a zero. The inner idiom is the one from Chapter 7: `lea r8d,[rax-0x61]; cmp r8b,0x1a; cmovb eax,ecx` with `ecx = rax - 0x20`. It subtracts 32 from a byte **if and only if** the byte is between `a` and `z`: an **upper-casing** transformation. So `copy_name` *copies, truncates to 15 and upper-cases*.
- `lea rsi,[rsp+0x10]` (the call to `0x401180`): the out-parameter is the struct's offset `0x10` (`qty`). The function reads `rdi` as text, and the body has the decimal-parsing idiom: `lea edx,[rdx+rdx*4]` (×5) then `lea edx,[rax+rdx*2-0x30]` (×2, plus the digit, minus `'0'`): `v = v*10 + (c - '0')`. It returns 1 in `eax` on success (after storing `edx` through `rsi`), 0 on a non-digit (`cmp cl,9; ja`).
- `lea rsi,[rsp+0x14]` (the call to `0x4011ce`): the out-parameter is offset `0x14` (`code`). The body has two ranges (`'0'..'9'` and `'a'..'f'`), `sub eax,0x57` (`'a' - 10`), and `shl edx,4; add edx,eax`: **hexadecimal**.

**Step 4: the decisions.** After the calls, the program decides. `lea eax,[rbx-1]; cmp eax,0x62; jbe` is the idiom for a range check `1 <= qty <= 99` as one unsigned comparison (`qty - 1 <= 98`); `cmp DWORD PTR [rsp+0x14],0` rejects a zero code. Each failing path calls `puts` with one of three strings in `.rodata`, which you can read with `strings`. Those three branches are the **sinks that decide**. The last one, the accepting path, calls `checksum` and then `printf` with the format `OK %s %d %08x`.

**Step 5: the transformation in the middle.** `checksum` (`0x40127a`) is the part you cannot guess: read it.

<!-- run: objdump -d -M intel --no-show-raw-insn --start-address=0x40127a --stop-address=0x4012c6 out/recfilter | tail -n +7 -->
```text
000000000040127a <.text+0x1fa>:
  40127a:	movzx  eax,BYTE PTR [rdi]
  40127d:	test   al,al
  40127f:	je     4012c6 <__printf_chk@plt+0x276>
  401281:	mov    rsi,rdi
  401284:	mov    ecx,0x7
  401289:	nop
  40128a:	data16 cs nop WORD PTR [rax+rax*1+0x0]
  401295:	data16 cs nop WORD PTR [rax+rax*1+0x0]
  4012a0:	mov    edx,ecx
  4012a2:	shl    edx,0x5
  4012a5:	sub    edx,ecx
  4012a7:	movzx  eax,al
  4012aa:	lea    ecx,[rax+rdx*1]
  4012ad:	add    rsi,0x1
  4012b1:	movzx  eax,BYTE PTR [rsi]
  4012b4:	test   al,al
  4012b6:	jne    4012a0 <__printf_chk@plt+0x250>
  4012b8:	xor    ecx,DWORD PTR [rdi+0x10]
  4012bb:	mov    eax,ecx
  4012bd:	shl    eax,0x5
  4012c0:	add    eax,ecx
  4012c2:	add    eax,DWORD PTR [rdi+0x14]
  4012c5:	ret
```

The loop body `mov edx,ecx; shl edx,5; sub edx,ecx; movzx eax,al; lea ecx,[rax+rdx]` is `h = h*31 + c` (`h*32 - h` is `h*31`). The starting value is `mov ecx,7`. After the loop: `xor ecx,[rdi+0x10]` (`h ^= qty`), then `shl eax,5; add eax,ecx` (`h*33`) and `add eax,[rdi+0x14]` (`+ code`). Seven constants and four operations: you can now write the function.

## 10.4 Writing down what you found, and proving it

A finding is only a finding when it can fail. [`model_recfilter.py`](model_recfilter.py) is the whole of §10.3 as a program: the tokenizer, the upper-casing copy truncated to 15, the decimal and hexadecimal parsers, the range checks, the checksum and the output format. Run both on the same input and compare:

<!-- run: bash -c 'diff <(./out/recfilter < samples/records.txt) <(python3 model_recfilter.py < samples/records.txt) && echo "identical output"' -->
```text
identical output
```

Six lines is not much evidence. `check_chapter.py` runs both programs on 300 random inputs (odd spacing, names of every length, quantities such as `0`, `007`, `100` and `5a`, codes such as `0`, `zz` and `fffffffff`) and demands the same output and exit status every time. It passes; that is the standard of proof for a recovered function: **a model that agrees with the original on inputs you did not choose**. A model that agrees on six lines you picked is a guess.

## 10.5 Watching a value move: registers at the call boundary

The tokenizer, the copy and the parsers have now been read; but a data-flow question is often about *this particular run*: what did `parse_qty` receive, and what did it return? You can read that from the registers, because the calling convention says where they are. The script [`calltrace.py`](calltrace.py) does it for you: it stops at the entry of each helper (the addresses from §10.3), prints the arguments the way the convention says they are laid out (`rdi` is the first, `rsi` the second, `edx` the third), and stops again at the return address to print `eax` and the out-parameter. 


```text
   handle_line (the caller)                     parse_qty (the callee)
   +-----------------------------+              +------------------------------------------+
   | rdi = word[1]  (text "7")   | ---------->  | rdi: a POINTER into the line buffer       |
   | rsi = rsp + 0x10  (&r.qty)  | ---------->  | rsi: an OUT-PARAMETER, where to put 7     |
   |                             |              |   loop over the digits, v = v*10 + digit  |
   | eax = 1   (success)         | <----------  | eax: the RETURN VALUE   (1 or 0)          |
   | [rsp + 0x10] = 7            | <----------  | [rsi] = 7: the result, written THROUGH rsi |
   +-----------------------------+              +------------------------------------------+
```

For the first record, `bolt 7 ff`:

<!-- run: python3 calltrace.py out/recfilter samples/records.txt -->
```text
copy_name  called:   a source string  rsi = 'bolt'   limit n = edx = 16
copy_name  returned: the destination now holds 'BOLT'
parse_qty  called:   the text  rdi = '7'   out pointer rsi
parse_qty  returned: eax = 1,  *rsi = 7
parse_code called:   the text  rdi = 'ff'   out pointer rsi
parse_code returned: eax = 1,  *rsi = 0xff
checksum   called:   the record  rdi: name = 'BOLT', qty = 7, code = 0xff
checksum   returned: eax = 0x10bcbb7a
```

Follow the three values through the table. The text `'7'` goes into `parse_qty`, which returns `1` (success) and stores the number `7` through the pointer in `rsi`; that stored number is the `qty` field that `checksum` later reads at `rdi+16`. The text `'ff'` becomes `0xff`. The name `bolt` becomes `BOLT`. And the three values together, with the constants of §10.3, make `0x10bcbb7a`. **Every value in the output of the program is in this table**: the price `22` is `7*3+1` (the `lea ecx,[rbx+rbx*2+1]` before the `printf`), the checksum is the last line, the name is the destination of the copy.

## 10.6 Who touches this byte? Hardware watchpoints

Reading registers shows values at *boundaries*. Sometimes the question is about *a place*: **which instructions read or write this byte?** A **hardware watchpoint** answers it. The processor has four debug address registers; gdb loads one with an address, and the CPU stops the program **after any instruction that accesses that address**. No instrumentation, no single-stepping, no change to the program ([Intel SDM](https://www.intel.com/content/www/us/en/developer/articles/technical/intel-sdm.html), volume 3, chapter 18, debug registers; gdb: `awatch`, `rwatch`, `watch`).

[`watchlog.py`](watchlog.py) wraps the gdb session: it stops on entry to `copy_name`, puts an *access* watchpoint on the first byte of the destination (`awatch *(char*)$rdi`), and lists the next four accesses. The **first byte of the name** is the data we follow; the script prints each access's kind, the address of the instruction *after* the access (that is where the processor stops), and the function that contains it (looked up in the symbol build: it is the only use of the answer key):

<!-- run: python3 watchlog.py out/recfilter out/recfilter_key 0x40121b samples/records.txt 4 -->
```text
 #  access          pc  in
 1  write     0x40125c  copy_name
 2  read      0x40127d  checksum
 3  read             -  libc
 4  read             -  libc
```

```text
   time -->
   copy_name     checksum        printf("%s", name)        printf("%s", name)
   writes 'B'    reads 'B'       strlen of the string      copies the bytes into stdio's buffer
   (0x40125c)    (0x40127d)      (libc)                    (libc)
        |             |                |                         |
   [name[0]] ----------------------------------------------------------------->   one byte, four accesses
```

That is the whole life of the first letter of the name: **written once** by the copy, **read by the checksum** and **read twice more inside the C library** when `printf` prints it (on this machine gdb names the two library functions `__strlen_evex` and a `memcpy` variant: names that depend on the processor, which is why the table says only `libc`). There is no fifth use; if the byte were also compared with something, or copied elsewhere in the program, it would show up here. A watchpoint answers "is this the only use?" with certainty, which static reading cannot.

Two facts to keep in mind. The reported address is **the instruction after** the access, because the processor traps after completing it. And there are only **four** debug registers: ask for a fifth watchpoint and gdb refuses (the documentation exercise shows the message).

## 10.7 Stack, heap and the file: where does a buffer live?

A buffer's address tells you its lifetime and, often, who owns it. You can tell by looking at the address and at how the code obtained it.

| Where | How the code gets it | What the address looks like | Lifetime |
|---|---|---|---|
| **stack** | `sub rsp, N`; the buffer is `[rsp + k]` (like `line` and `rec`) | high, near the top of the address space | until the function returns |
| **heap** | a call to `malloc` (or a wrapper) returns it in `rax` | just above the program's image or in `[heap]` (or an anonymous mapping for big blocks) | until `free` |
| **file** | an address inside the executable: `lea rdi,[rip+X]`, or an absolute address in a non-PIE binary | inside the program's own mapping | the whole run (constants in `.rodata`, writable data in `.data`) |

curl's request is a good example of a heap buffer. The script [`urlflow.py send`](urlflow.py) runs the stripped curl under gdb against a throwaway local server, stops at the first `sendto` system call (the one that sends the HTTP request), and shows what is about to be sent, **which memory it is in**, and the chain of functions that called it:

<!-- run: python3 urlflow.py send -->
```text
sendto was asked to send 88 bytes:
  "GET /hello.txt HTTP/1.1\r\nHost: 127.0.0.1:18097\r\nUser-Agent: curl/8.23.0\r\nAccept: */*\r\n\r\n"
the bytes are in memory that gdb labels: [heap]
who called it (innermost first):
  cf_socket_send               +0x0065  (function starts at 0x60290, 387 bytes)
  Curl_conn_send               +0x0048  (function starts at 0x654e0, 129 bytes)
  Curl_xfer_send               +0x0030  (function starts at 0x4d4b0, 100 bytes)
  xfer_send                    +0x00a4  (function starts at 0x43a50, 364 bytes)
  Curl_req_send                +0x00e3  (function starts at 0x44670, 281 bytes)
  Curl_http                    +0x0d69  (function starts at 0x744d0, 7364 bytes)
  multi_runsingle              +0x0708  (function starts at 0x3a9d0, 5085 bytes)
  multi_perform                +0x00d6  (function starts at 0x3c800, 844 bytes)
  curl_multi_perform           +0x007b  (function starts at 0x3cb50, 134 bytes)
  easy_perform.constprop.0     +0x021d  (function starts at 0x2be10, 831 bytes)
  curl_easy_perform            +0x0078  (function starts at 0x2c3f0, 131 bytes)
  operate                      +0x0783  (function starts at 0x22550, 2453 bytes)
  main                         +0x00f5  (function starts at 0xdda0, 260 bytes)
```

The buffer that holds the request is in **`[heap]`**. The text before `sendto` was assembled there, one piece at a time, by the functions further up the chain, which is the next section's subject, and by the time it reaches `sendto` it is a flat 88 bytes: the request line, three headers and a blank line. The function names come from the symbol build (the answer key); in the stripped binary you would see `?? ()` in every frame and the addresses `0x60290`, `0x654e0`, `0x4d4b0` and so on. Note which of them is **`Curl_http`**: that is the function that built the request, and it is called through a pointer table that [Chapter 11](../11-recovering-functions-and-interfaces/README.md) takes apart.

## 10.8 Lab 2: following the URL through curl

The input of this lab is the argument on the command line, `file:///tmp/book2-ch9/hello.txt`. The **question**: through which functions does it travel before the program does anything with it, and where is it *consumed* (the sink)? Strip the question to what a stripped binary lets you do: find a function that must see the URL, stop in it, and ask who called it.

The case study's plan ([README](../../case-study/README.md)) names one: **`curl_url_set`**, the URL parser of libcurl, at file address `0x553e0` (Ghidra shows `0x1553e0`; gdb shows `0x5555555a93e0`, the address with the base `0x555555554000` that the kernel gives a PIE program when gdb switches randomization off). Chapter 8 shows how to find such a function from its strings; here we take the address and ask what the program does at that point. [`urlflow.py url`](urlflow.py) sets a breakpoint there, prints the three arguments of the first calls (`rsi` = which part of the URL, `rdx` = the text, `ecx` = flags, from the prototype you will recover in Chapter 11) and the chain of callers of the first call:

<!-- run: python3 urlflow.py url file:///tmp/book2-ch9/hello.txt -->
```text
curl_url_set was called 2 times; the first 2:
  what= 0  flags= 0x208  part=file:///tmp/book2-ch9/hello.txt
  what= 0  flags= 0x208  part=file:///tmp/book2-ch9/hello.txt
who called it the first time (innermost first):
  curl_url_set                 +0x0000  (function starts at 0x553e0, 3507 bytes)
  config2setopts               +0x005d  (function starts at 0xe1c0, 11346 bytes)
  create_single                +0x0980  (function starts at 0x20ae0, 4051 bytes)
  create_transfer              +0x0125  (function starts at 0x21ac0, 1270 bytes)
  operate                      +0x06ef  (function starts at 0x22550, 2453 bytes)
  main                         +0x00f5  (function starts at 0xdda0, 260 bytes)
```

```text
   argv[1] = "file:///tmp/book2-ch9/hello.txt"
        |
   main              (0xdda0,    260 bytes)    the SOURCE: the argument arrives here
        |  calls
   operate           (0x22550, 2,453 bytes)
        |
   create_transfer   (0x21ac0, 1,270 bytes)
        |
   create_single     (0x20ae0, 4,051 bytes)
        |
   config2setopts    (0xe1c0, 11,346 bytes)    hands the text to the URL parser ...
        |
   curl_url_set      (0x553e0, 3,507 bytes)    ... the SINK we stopped at: what = 0, part = the whole URL
```

The result is a data-flow path, written from sink to source: `main` calls `operate`, which calls `create_transfer`, which calls `create_single`, which calls `config2setopts`, which calls `curl_url_set` with `what = 0` (the whole URL: `CURLUPART_URL`) and the text of the argument. The chain is **six functions deep**. The same text is passed a second time later in the run by a different caller (the **flags** `0x208` are the two bits `CURLU_GUESS_SCHEME` and `CURLU_NON_SUPPORT_SCHEME`, in `include/curl/urlapi.h`).

<!-- expect: python3 urlflow.py url file:///tmp/book2-ch9/hello.txt | grep -c 'what= 0' => 2 -->

Look at what the method did and did not need. It needed **one address** and a debugger; it did not need the names, and it did not need to read a single function body. The **source** is `argv[1]`, the **path** is those six calls, the **sink** is the parser. To see where the parsed pieces go next you would repeat the method with a breakpoint further down the chain (§10.7 followed the other end: the request that leaves the program). The **return value** travels the other way: `curl_url_set` returns a `CURLUcode`, and the exit status of the whole program is the `CURLcode` that comes back up the same six frames. Which brings us to a table.

## 10.9 Recovering a table without running anything

Programs hide their data in tables as often as in code. `curl_easy_strerror` turns an error number into a message (`curl -sS http://127.0.0.1:18099/` on a closed port prints `curl: (7) Failed to connect to 127.0.0.1:18099 after 0 ms: Could not connect to server` and exits with status 7). The compiler turned the `switch` into a **jump table**: a bounds check (`cmp edi,0x65; ja default`), an array of 32-bit offsets, and at each target `lea rax,[rip+string]; ret`. [`strerror_table.py`](strerror_table.py) reads the table straight out of the **stripped file**, starting from nothing but the function's address, and follows each entry to its string:

<!-- run: python3 strerror_table.py --count -->
```text
bounds check: codes 0 to 101  (102 entries); jump table at 0xa2aa0; 88 distinct messages; anything else returns 'Unknown error'
```

The check `cmp edi,0x65` bounds the code at 101, so the table has **102 entries**, and the function returns `"Unknown error"` for anything else. A few of them:

<!-- run: python3 strerror_table.py 0 1 6 7 22 28 -->
```text
  0  No error
  1  Unsupported protocol
  6  Could not resolve hostname
  7  Could not connect to server
 22  HTTP response code said error
 28  Timeout was reached
```

```text
   curl_easy_strerror(code)                                 the jump table in .rodata (102 entries, 4 bytes each)
   cmp  edi, 0x65 ; ja  default  --------------------->     code > 101 : "Unknown error"
   lea  rdx, [rip + table]                                  +------+------+------+-- ... --+------+
   movsxd rax, [rdx + rdi*4]  ----- code selects ---->      | off0 | off1 | off2 |         |off101|
   add  rax, rdx ; jmp rax                                  +------+------+------+-- ... --+------+
                                                                     offsets are relative to the table
   target for code 7:  lea rax, [rip + string] ; ret   ---->   "Could not connect to server"
```

<!-- expect: python3 strerror_table.py | grep -c 'Unknown error' => 15 -->
Fifteen of the 102 codes return the same fallback string: the retired codes (the header calls them `CURLE_OBSOLETE...`) have no case of their own and fall through to `"Unknown error"`. The other 87 each have a message, and all 87 are the ones in the source.

The program never ran. This is **static** data flow: the *value* 7 (from a branch you cannot see yet) selects the *string* `Could not connect to server`, and now you know the pairing for all 102 codes. The strings are what the user sees; the numbers are also the exit statuses (`curl: (7)` and `echo $?` print 7). The names of the constants (`CURLE_COULDNT_CONNECT`) are in the public header `include/curl/curl.h`, which is the answer key to the numbering: `check_chapter.py` compares every message with the header and with `docs/libcurl/libcurl-errors.md` of the pinned tarball.

## 10.10 What data flow analysis cannot tell you

- **Copies that are not there.** The optimizer removes copies, keeps values in registers and merges buffers. A source-level `char buf[16]` can be **a register and nothing else**. §10.3 worked because `-O1` keeps the struct on the stack; at `-O2` more of it would vanish.
- **Indirect writes.** A store through a pointer whose value you do not know (`mov [rax+rdx],cl`) can write *anything*. Static reading must assume the worst; a watchpoint or a run settles it for one run.
- **Library code.** `printf`, `memcpy` and `strlen` are black boxes at the import; the watchpoint of §10.6 stopped *inside* them. Their effect is documented; trust the documentation ([`man 3 strlen`](https://man7.org/linux/man-pages/man3/strlen.3.html)), not your guess.
- **One run is one run.** A trace shows what happened on this input. The model of §10.4 is the way to turn a trace into a claim about all inputs: and the only honest test of the claim is inputs you did not pick.

## 10.11 Guided exercises

Each exercise has a solution in [`../../exercises/solutions/ch10/`](../../exercises/solutions/ch10/), and `check_ch10.py` re-derives every answer.

1. **The input buffer.** Where does `recfilter` keep the line it reads, how many bytes does it have, and how do you know the size is not 135 (the frame size minus the saved registers)? Give the instructions that prove it.
2. **The longest name.** What is the longest name that comes out of `recfilter` unchanged apart from case? Run it with a 30-character name and explain the output from `copy_name`'s code (not from the source).
3. **The first byte of the line.** Run `watchlog.py` with the entry set to `handle_line` (`0x4012cd`) and the input's first record, and list which functions touch the first byte of the *line* itself, in order. How does your list change the picture of "the line is a buffer that is split in place"?
4. **From the output back to the input.** The program printed `OK SPROCKET-WITH-A 10 83ee705b` for one record. What were the quantity and the code? Use the checksum formula and your model; do not look at `records.txt`.
5. **A longer chain.** Run `urlflow.py url` with an `http://` URL. Which function of the chain is the *largest*, and what is its size in the symbol build? Which of the six frames are the same as for the `file://` URL?
6. **A header on the wire.** Run `urlflow.py send -H 'X-Lab: 1'`. By how many bytes did the request grow, and why exactly that many?

## 10.12 Independent challenge

[`samples/mystery_pipe.c`](samples/mystery_pipe.c)'s binary is `out/mystery_pipe` (stripped); its source is hidden in the answer-key directory. It reads one line from standard input and prints **hexadecimal bytes**. The file [`samples/cipher.hex`](samples/cipher.hex) is the output it produced for a secret sentence. **Recover the sentence.** You will need to find the source (`fgets`), the table (a constant of eight bytes in `.rodata`), the transformation applied to each byte and what depends on the *position* of the byte in the line, and write the inverse. Hints: `i % 3` in compiled code does not use a division (Chapter 7, §7.5), and a byte rotate is a single instruction (`rol`). Verify your decoder by encoding its output with the real program and comparing it with `cipher.hex`.

## 10.13 Documentation exercise

How many hardware watchpoints can the x86-64 processor hold, and what does gdb do when you ask for more? Find the number in the **Intel SDM** (volume 3, the chapter on debug registers) and the behaviour in the **gdb manual** (the section on watchpoints, and `show can-use-hw-watchpoints`). Then **test it**: set five access watchpoints on five different addresses of `recfilter` and `continue`, and record the exact message gdb prints.

## 10.14 Summary

- Every investigation of data has a **source**, a **path** and a **sink**. The sources of a stripped program are in its **imports** and its **system calls**; the sinks that matter are decisions, sizes, indexes and output.
- Follow a value between functions with the **calling convention**: `rdi`, `rsi`, `rdx`, `rcx`, `r8`, `r9` in, `rax` out. Read the registers at the entry and at the return address.
- A pointer is not a copy. Check what the callee writes through it, and whether the bytes it points to are shared with something else.
- A buffer's **size** is in the instruction that makes it (`sub rsp`), in the call that fills it (`fgets`'s `esi`) and in the loop that bounds it (`cmp` with `n - 1`).
- A **hardware watchpoint** lists every access to a byte, exactly, for one run. It reports the address *after* the access, and there are four of them.
- A recovered function is a claim; a **model tested on inputs you did not pick** is the evidence.
- Tables in a stripped program are readable from the file: a bounds check, an array of offsets, and a target that loads a string.

## 10.15 What to carry forward

- [Chapter 11](../11-recovering-functions-and-interfaces/README.md) turns the calls of this chapter into **prototypes**, finds the functions that no call reaches, and takes apart the table of function pointers that `Curl_http` was called through.
- The helpers of this chapter ([`curlkey.py`](curlkey.py) for the answer key, [`watchlog.py`](watchlog.py), [`urlflow.py`](urlflow.py)) are reused later in the book.
- The three address spaces of the case study (file, Ghidra `+0x100000`, gdb `+0x555555554000`) are the usual way to lose an afternoon: the first thing to do with an address from any tool is to say *which* address it is.
