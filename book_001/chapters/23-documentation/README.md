# Chapter 23 — Documentation as a Programming Skill

**Prerequisites:** the "Look it up" callouts of every earlier chapter. This chapter is where you learn to do without them: it turns the habit of *being told where to look* into the skill of *knowing where to look*. It has no new instructions. It does have an OSE milestone: the character manager gets a real manual page.

**By the end of this chapter you can:**
- Say which document answers a given question: a manual page, a header file, the Intel manual, an ABI document, a tool's own `--help`, or an experiment.
- Read a **manual page** (its sections, its conventions, the C syntax in its `SYNOPSIS`) and find the page you need with `man -k`.
- Read an **entry of the Intel manual**: the opcode table, the operand encoding, the pseudocode, the flags, and the exceptions.
- Find a **constant, a system call number, or a structure** in the system headers.
- Know when a document is **silent or wrong**, and settle the question with a small experiment.
- Write documentation that stays true: comment headers, a README, a manual page, and a test that fails when they drift from the code.

## 23.1 Why this is a skill

By now you have used four kinds of reference: the manual pages (`man 2 write`), the Intel manual (the entry for `DIV`), the System V ABI, and the headers (`unistd_64.h`). Nobody remembers them; programmers *look things up*, quickly, in the right place. A beginner with a good method finds in two minutes what an expert with a poor one hunts for all afternoon. There is a second reason too: the next machine in Part V will have a manual you have never seen, and the book cannot walk you through all of it.

It helps to know what *kind* of document you have, because each is good at one job:

| Kind | Good for | Bad for | Example here |
|---|---|---|---|
| **Reference** | the exact answer to a precise question: a number, a register, a flag | learning a topic from nothing | `man 2 write`, the Intel instruction entries, `unistd_64.h` |
| **Tutorial** | a guided first path through a subject | looking something up later | this book's chapters |
| **How-to** | getting one specific job done | understanding why it works | a README's "build and run" |
| **Explanation** | the reasoning, background, and trade-offs | exact details | the Linux `man 7` overviews, the ABI's rationale |

Asking "what kind of question is this?" tells you where to go. *What register holds the fourth argument?* is a reference question. *Why does a pipe write get split?* is an explanation question (`man 7 pipe`). *How do I build a shared library?* is a how-to.

## 23.2 Manual pages

A **manual page** is reference documentation that ships with the software and is read with `man`. It is the first place to look for any command, system call, C library function, file format, or Linux subsystem on your machine, and it matches the version you have installed.

**Sections.** A name can exist in several sections, so a page is named by name and section (`write(2)`). The sections are listed in `man 7 man-pages`:

| Section | Contents | Examples |
|---|---|---|
| 1 | user commands (programs) | `man 1 strace`, `man 1 ls` |
| 2 | system calls | `man 2 write`, `man 2 open` |
| 3 | library calls (the C library, except the system call wrappers) | `man 3 printf`, `man 3 fopen` |
| 4 | special files (devices) | `man 4 console_codes` |
| 5 | file formats and configuration | `man 5 elf`, `man 5 core` |
| 7 | overviews, conventions, miscellany | `man 7 signal`, `man 7 pipe`, `man 7 ascii` |
| 8 | system administration commands | `man 8 ld.so` |

`man printf` shows the *first* match, which is the shell command `printf(1)`; `man 3 printf` shows the C library function. When a name is ambiguous, ask for the section (`man -a printf` shows every match, one after another).

**Finding a page.** You often do not know the name:

<!-- expect: man -k 'copy files' => cp (1)               - copy files and directories -->
<!-- expect: whatis write => write (2)            - write to a file descriptor -->
<!-- expect: man -w 2 write | grep -c write => 1 -->
```console
$ man -k 'copy files'              # search the one-line descriptions (same as: apropos)
cp (1)               - copy files and directories
$ whatis write                     # which pages have this name?
write (1)            - send a message to another user
write (2)            - write to a file descriptor
$ man -f read                      # the same as whatis
$ apropos -s 2 'file descriptor'   # only section 2
close (2)            - close a file descriptor
$ man -w 2 write                   # where is the page file? (useful when man says "no entry")
```

(The `write (1)` line appears only where the `write` user command is installed; on a machine without it, `whatis write` lists just the section 2 page, as it did when this was tested again.)

**Anatomy.** Pages use a conventional set of headings (`man 7 man-pages` lists them); knowing what each is for lets you jump to it:

| Heading | Look here for |
|---|---|
| **NAME**, **SYNOPSIS** | what it is; the exact C declaration or command-line form |
| **DESCRIPTION** | what it does, argument by argument |
| **RETURN VALUE** (**EXIT STATUS** for commands) | what the result means, including how failure is reported |
| **ERRORS** | every error number it can return and the cause of each |
| **NOTES**, **CAVEATS**, **BUGS** | the things that go wrong: partial results, kernel versus library differences, known limits |
| **EXAMPLES**, **SEE ALSO** | a working program; the neighbouring pages |

Inside the viewer: `/word` searches (`n` for the next match), `g` and `G` go to the start and end, `q` quits. For scripts, `man 2 write | col -b` removes the formatting.

**The C in the SYNOPSIS.** The assembly programmer reads the C declaration as a *description of registers*: parameters go, in order, to `rdi`, `rsi`, `rdx`, `r10`, `r8`, `r9` for a system call (the table in `man 2 syscall`), and the result comes back in `rax`. Recent pages use two bits of C syntax that look odd the first time:

```text
ssize_t write(size_t count; int fd, const void buf[count], size_t count);
int open(const char *path, int flags, ... /* mode_t mode */ );
```

In the first line, everything before the `;` only *declares* `count` so that the array `buf[count]` can say "`count` bytes long"; the real parameters are the ones after it: `fd`, `buf`, `count`. In the second, `...` marks an optional argument of the C wrapper; the kernel call still has a third argument (`mode`, used only when creating a file). The tool [`syscallinfo.py`](syscallinfo.py) does this reading for you and prints the answer I would give by hand:

<!-- expect: python3 -I syscallinfo.py write => write: system call number 1   (mov eax, 1) -->
<!-- expect: python3 -I syscallinfo.py write => rdx = size_t count -->
<!-- expect: python3 -I syscallinfo.py open => open: system call number 2   (mov eax, 2) -->
<!-- expect: python3 -I syscallinfo.py open => rdx = mode_t mode   (optional in the C wrapper; the kernel reads the register) -->
```console
$ python3 -I syscallinfo.py write
write: system call number 1   (mov eax, 1)
  ssize_t write(size_t count; int fd, const void buf[count], size_t count);
  rdi = int fd
  rsi = const void buf[count]
  rdx = size_t count
$ python3 -I syscallinfo.py open
open: system call number 2   (mov eax, 2)
  int open(const char *path, int flags, ... /* mode_t mode */ );
  rdi = const char *path
  rsi = int flags
  rdx = mode_t mode   (optional in the C wrapper; the kernel reads the register)
```

(It also knows that `exit` is documented as `_exit(2)`.) The tool is 60 lines, and it is a good example of the chapter's point: the documentation on your machine is *data*, and a few lines of code can query it. `make test` checks the tool against the kernel header and against every system call number in Appendix D.

**What the page describes is the C library wrapper.** `man 2 read` says the function "returns −1 and sets `errno`". The raw system call, which is what your assembly program makes, returns the negated error number in `rax` (Appendix D §D.4). The page is not wrong; it describes the layer above the one you are using. Whenever you use a manual page for a raw system call, ask "is this the wrapper or the kernel?"

> **Look it up.** `man 7 man-pages` ([man-pages(7)](https://man7.org/linux/man-pages/man7/man-pages.7.html)): the sections and the headings of a page. `man 2 syscall` ([syscall(2)](https://man7.org/linux/man-pages/man2/syscall.2.html)): the register table for every architecture. `man man` ([man(1)](https://man7.org/linux/man-pages/man1/man.1.html)): options such as `-k`, `-f`, `-w`, and `-l FILE` (read a page file directly).

## 23.3 Constants and structures: ask the headers

A manual page tells you *that* `open` takes flags. The **value** of a flag is in a header file, which is also the authority for system call numbers and error numbers, because the C compiler reads the same files:

<!-- expect: grep -n 'define O_NONBLOCK' /usr/include/asm-generic/fcntl.h => #define O_NONBLOCK -->
<!-- expect: grep -n -w __NR_write /usr/include/x86_64-linux-gnu/asm/unistd_64.h => 5:#define __NR_write 1 -->
```console
$ grep -n 'define O_NONBLOCK' /usr/include/asm-generic/fcntl.h
38:#define O_NONBLOCK	00004000
$ grep -n -w __NR_write /usr/include/x86_64-linux-gnu/asm/unistd_64.h
5:#define __NR_write 1
$ grep -n 'define ENOENT' /usr/include/asm-generic/errno-base.h
6:#define	ENOENT		 2	/* No such file or directory */
```

Two details matter. `00004000` is **octal** (a leading zero, as in Chapter 3), so `O_NONBLOCK` is 2048 decimal. And the files are found by their *role*: system call numbers are in `asm/unistd_64.h` (the `_64` is the x86-64 table; the 32-bit table is different, as Chapter 2 showed), flag values in `asm-generic/fcntl.h`, error numbers in `asm-generic/errno-base.h` and `asm-generic/errno.h`, and limits such as `PIPE_BUF` in `linux/limits.h`. If you do not know the file, search them all: `grep -rn 'define O_CLOEXEC' /usr/include`.

For the layout of a structure, look at its `struct` in the header, and remember Chapter 12: the compiler adds padding, so you also need the offsets. `man 2 stat` shows `struct stat` in prose; the header shows the exact fields.

## 23.4 The Intel manual

The *Intel® 64 and IA-32 Architectures Software Developer's Manual* is the authority on what an instruction does. It is large (the combined PDF has more than 5,000 pages), so the skill is to go straight to the right place. It consists of ten volumes, which the combined PDF gathers:

| Volume | Contents | You use it for |
|---|---|---|
| **1** Basic Architecture | registers, data types, operand addressing, how instructions are described | the registers and flags (Chapters 4 and 5); the notation |
| **2** Instruction Set Reference, A–L, M–U, V, W–Z | **one entry per instruction, alphabetically** | "what does this instruction do?" |
| **3** System Programming Guide (four parts) | privilege levels, paging, interrupts, segments | Part V (real mode, UEFI); `syscall` details |
| **4** Model-Specific Registers | chip-specific registers | rarely |

The instruction entries are in volume 2, ordered by name (the table of contents has a page for each), and every entry has the same parts in the same order. Here is the entry for `DIV`, which Chapter 4 used, read the way you read any other:

| Part of the entry | What `DIV` shows | Why you care |
|---|---|---|
| **Opcode table** | rows `F6 /6` (`DIV r/m8`), `F7 /6` (`r/m16`, `r/m32`) and `REX.W + F7 /6` (`DIV r/m64`), each with *valid* for 64-bit mode and a one-line description: "Unsigned divide RDX:RAX by r/m64, with result stored in RAX := Quotient, RDX := Remainder" | the instruction forms, and which are available in 64-bit mode |
| **Instruction Operand Encoding** | `M`: operand 1 is `ModRM:r/m` | which operand is encoded how |
| **Description** | "Non-integral results are truncated (chopped) towards 0 ... Overflow is indicated with the #DE (divide error) exception rather than with the CF flag. ... In 64-bit mode, the instruction's default operation size is 32 bits." | the rules; the reason Chapter 4's broken program (garbage left in `edx`, so the quotient did not fit) died with SIGFPE although the divisor was not zero |
| **Operation** | pseudocode: `IF SRC = 0 THEN #DE; FI;` then, for 64 bits, `temp := RDX:RAX / SRC; IF temp > FFFFFFFFFFFFFFFFH THEN #DE ELSE RAX := temp; RDX := RDX:RAX MOD SRC` | the exact behaviour, including the two ways to get a divide error |
| **Flags Affected** | "The CF, OF, SF, ZF, AF, and PF flags are undefined." | do **not** read flags after a `div` |
| **Exceptions** | per mode: `#DE` "If the source operand (divisor) is 0", `#GP(0)`, `#SS(0)`, `#PF`, `#UD` | what can go wrong, and the signal you will see (`#DE` is SIGFPE: Chapter 4's broken program) |

**The notation of the opcode column** is explained once, in volume 2 at the start of chapter 3, in the section *Interpreting the Instruction Reference Pages* (3.1), and it is worth learning because it lets you decode bytes by hand: `/6` means "the ModRM byte's *reg* field is the digit 6, an opcode extension"; `/r` means the *reg* field holds a register operand; `ib`, `iw`, `id` are 1-, 2-, 4-byte immediates; `REX.W` is a REX prefix with its W bit set, which selects 64-bit operand size (the byte is `0x48` when, as here, no extra registers are used). Put these together and the entry predicts what the assembler produces. `div rcx` is `REX.W + F7 /6` with `rcx` (register code 1) as the `r/m` operand, so the bytes are `48` (REX.W), `F7`, and a ModRM byte of mod `11` (a register), reg `110` (the 6), r/m `001` (rcx): `11 110 001` = `F1`. Ask the assembler:

<!-- run: ./bytes.sh 'div rcx' 'div ecx' 'mul rcx' -->
```console
$ ./bytes.sh 'div rcx' 'div ecx' 'mul rcx'
div rcx                -> 48 f7 f1
div ecx                -> f7 f1
mul rcx                -> 48 f7 e1
```

The manual's prediction was right: `48 f7 f1`. Without `REX.W` it is the 32-bit form (`f7 f1`), and `mul` is the same opcode `F7` with the digit **4** in the reg field (`11 100 001` = `E1`), which is why the manual lists both under `F7`. [`bytes.sh`](bytes.sh) is the other tool of this chapter: it assembles one instruction and shows its bytes (or, with `--dis`, turns bytes back into an instruction), and this is the experiment that checks your reading of an entry.

**Two more entries, read quickly.** `INT3` is in the entry named `INT n/INTO/INT3/INT1—Call to Interrupt Procedure`, whose first table row is `CC INT3 ... Generate breakpoint trap`; the text calls it a "one-byte opcode (CC)" for the debug exception handler and recommends it for software breakpoints. `UD2` is in `UD—Undefined Instruction`, opcode `0F 0B`: "This instruction is provided for software testing to explicitly generate an invalid opcode exception. The opcodes for this instruction are reserved for this purpose." Those are the two traps of Chapter 22. And `SYSCALL`, whose *Operation* section is the answer to a question the manual page `man 2 syscall` never answers: it starts with `RCX := RIP; R11 := RFLAGS`, so **`syscall` destroys `rcx` and `r11`**, which Chapter 6 told you without proof.

**Which document holds which fact** is the most useful lesson here. Three documents are needed to call `write` correctly, and none of them has all of it:

| Question | The answer lives in |
|---|---|
| What are the system call's number and parameters? | the header (`unistd_64.h`) and `man 2 write` |
| In which registers do the parameters go, and what is the result register? | `man 2 syscall` (the table), and the psABI for function calls |
| Which registers does the `syscall` instruction itself change? | the Intel manual, entry `SYSCALL` |
| What does a negative result mean? | `man 3 errno`, `asm-generic/errno-base.h` (and §D.4) |

> **Look it up.** The manual: [Intel SDM](https://cdrdv2.intel.com/v1/dl/getContent/671200) (open the combined PDF, use the bookmarks panel or search for the entry title, e.g. `DIV—Unsigned Divide`). Edition numbers and page numbers change between releases, so cite an entry by its **title**, not a page. The landing page lists the current edition: [Intel SDM](https://www.intel.com/content/www/us/en/developer/articles/technical/intel-sdm.html). Appendix B has a tested cheat sheet; this section is for the other 95%.

## 23.5 ABI documents, the ELF format, and the kernel's side

Some questions are neither "how do I call this" nor "what does this instruction do", but **"what did everyone agree on?"** That is an ABI document:

| Document | Answers | Used in |
|---|---|---|
| the **System V AMD64 psABI** ([x86-64 ABI](https://gitlab.com/x86-psabi/x86-64-abi)) | function-call registers, which registers a function must preserve, stack alignment, the red zone, the initial process stack, relocation types | Chapters 9, 10, 24, 25 |
| the **ELF specification** ([Tool Interface Standard ELF](https://refspecs.linuxfoundation.org/elf/gabi4+/contents.html)) and `man 5 elf` | the file format: headers, sections, segments, symbols | Chapter 24 |
| `man 2 syscall`, `man 2 execve`, `man 7 signal` | the **kernel's** interface: system call registers, how a program starts, what signals mean | Chapters 2, 10, 22 |

Look up by *question*, not by section number (the numbers change between editions). "Where does a new process find its arguments?" is answered in two places that agree: the psABI's section on process initialization and `man 2 execve` ("in the new program, `argv[argc]` will be a null pointer" and "the `envp` array must be terminated by a null pointer"); Chapter 10's `args.asm` used exactly that. "What are the first four bytes of an executable?" is `man 5 elf`: `0x7f`, `'E'`, `'L'`, `'F'`, which a one-line check confirms: `head -c 4 /bin/ls | xxd -p` prints `7f454c46`.

## 23.6 The tools document themselves

Every tool answers `--help`, and many have a manual. For this book's toolchain:

| Tool | Where its documentation is | Example question and answer |
|---|---|---|
| `llvm-mc` | `llvm-mc --help`; the [llvm-mc guide](https://llvm.org/docs/CommandGuide/llvm-mc.html); the directives follow the GNU assembler, [Pseudo-Ops](https://sourceware.org/binutils/docs/as/Pseudo-Ops.html) | "which option picks the machine?" `--triple=<string>`, "Target triple to assemble for" |
| `llvm-objdump` | `llvm-objdump --help`; [llvm-objdump](https://llvm.org/docs/CommandGuide/llvm-objdump.html) | "how do I get colour?" `--disassembler-color=on` |
| `ld` | `man ld`; [GNU ld manual](https://sourceware.org/binutils/docs/ld/) | "what does `-e` do?" set the entry point (Chapter 24) |
| `make` | `man make`; the [GNU Make manual](https://www.gnu.org/software/make/manual/) | "what is `$<`?" see below |
| `lldb`, `gdb` | `help COMMAND` inside, [LLDB docs](https://lldb.llvm.org/), [GDB manual](https://sourceware.org/gdb/current/onlinedocs/gdb.html) | `help watchpoint set expression` |

Two practical points. First, on a default Ubuntu install the long GNU manuals (`info make`, `info as`, `info ld`) are **not installed**: `info --where make` here answers only `*manpages*`: there is no GNU manual to open. They are the packages `make-doc` and `binutils-doc` (`sudo apt install make-doc binutils-doc`), or you can use the same manuals online. The man pages (`man make`, `man ld`) are always present but shorter. Second, a manual and an experiment complement each other. For `make`'s automatic variables, read the manual *and* check:

<!-- expect: d=$(mktemp -d) && cd $d && printf 'out.txt: a.txt b.txt\n\t@echo "target=$@ first=$< all=$^"\n' > Makefile && touch a.txt b.txt && make; cd /; rm -rf $d => target=out.txt first=a.txt all=a.txt b.txt -->
```console
$ cat Makefile
out.txt: a.txt b.txt
	@echo "target=$@ first=$< all=$^"
$ make
target=out.txt first=a.txt all=a.txt b.txt
```

`$@` is the target, `$<` the first prerequisite, `$^` all of them. Having both the sentence from the manual and the output on your own screen is far more durable than either alone.

## 23.7 When the documentation is silent or wrong

Documentation can be **silent** (the fact is not there), **vague** (it can be read two ways), **out of date** (a different version), or **wrong**. You will meet all four, and this book has: `man 2 syscall` says nothing about `syscall` clobbering `rcx` and `r11` (the Intel manual does); `llvm-mc` accepts a line like `mov al, 300` that its documentation never promises it will reject (Chapter 2); LLDB's `memory region` printed `rwx` for an address the kernel said was unmapped (Chapter 22). The method:

1. **Check the version.** The manual page footer shows the version of the software it describes; the Intel manual's front page has an order number and edition (`253665-093US` on the copy I used); a tool prints `--version`. Ask whether *your* version matches.
2. **Find a second, independent source.** The kernel header and the man page; the man page and the Intel manual; a trace (`strace`) and the man page. When two agree you can rely on both; when they disagree, one has an error or describes a different layer.
3. **Run the smallest experiment** that separates the claims. An assembler question becomes one line through `bytes.sh`; a system call question becomes a ten-line program run under `strace`; a flags question becomes a `stepi` and a register read. You wrote dozens of these in earlier chapters.
4. **Record what you found**, with the command, in a comment or a note. Next year you will not remember which was right.

A word on **unofficial sources**. Blog posts, forum answers, tutorials, and answers produced by a chat assistant are all useful for *leads*: they tell you where to look and what to try. None of them is an authority: they are usually written for a different assembler (NASM, GNU `as` in AT&T syntax), a different operating system, or a different year, and an AI assistant will state something wrong in exactly the confident tone it uses for something right. Treat their claims as hypotheses in the sense of Chapter 22: test them with an experiment before they enter your code. This book follows the same rule: where it states a result, I ran it, and where it cites a document, the document is official.

## 23.8 Documenting your own code

You are now on the other end: your code needs documentation, because in six months you are the reader who does not remember. There are four layers, and each answers a different reader's question.

| Layer | Answers | In this book |
|---|---|---|
| **A comment on each function** | "How do I call this, and what does it change?" | the comment above every function in `lib/`: arguments, result, registers it changes |
| **A comment on a surprising line** | "Why is it written this way?" | `and eax, offset SLOTS - 1  # (head + count) mod SLOTS` |
| **A README** | "What is this, how do I build and run it, what is in the directory?" | [`projects/ose-character-manager/README.md`](../../projects/ose-character-manager/README.md) |
| **A specification or manual page** | "What exactly does it promise?" | the save-file format (Chapter 21); the manual page below |

A function comment states the **contract** (Chapter 14's word): what it needs, what it returns, what it destroys. Here is one from the library, in the shape that has been used since Chapter 9:

<!-- listing: ../../projects/ose-character-manager/lib/file_functions.inc:41-43 -->
```gas
# write_all(edi = fd, rsi = bytes, rdx = count) -> rax = 0 if EVERY byte was written, else -errno
# write may write fewer bytes than asked; this keeps going from where it stopped.
write_all:
```

It tells a caller everything needed to use the function without reading the body. Compare two comments on the same line:

```gas
    add   r12, rax                  # r12 += rax                              <- says what the code says
    add   r12, rax                  # advance past what was written ...        <- says why
    sub   r13, rax                  # ... and ask for only what is left
```

The first repeats the instruction in English and will become *wrong* if the code changes without it. The second records the intention, which is what the reader cannot get from the instruction itself. **Comment the why, name the what.** Good names do half the commenting: `.Lwrite_all_again`, `hp_max`, `FILE_MAX`.

**Documentation rots.** Code changes, and the text next to it does not. The cure is to make the documentation *checkable*:

- The examples in this book are run, and their output is pasted from the run.
- The tool [`check_tools.py`](check_tools.py) compares Appendix D's system call numbers with the kernel header: documentation checked against documentation.
- Other languages build this in: Rust's documentation comments contain code that `rustdoc --test` **runs** (§23.11); Python's `doctest` does the same for `>>>` examples.

## 23.9 OSE milestone: a manual page and a README

Directory: [`projects/ose-character-manager/docs/`](../../projects/ose-character-manager/docs/) and the project [`README.md`](../../projects/ose-character-manager/README.md)

The character manager now has a user manual in the form every Unix tool has: a **manual page**, [`ose-character.1`](../../projects/ose-character-manager/docs/ose-character.1), written in the `man` macro package of roff. The macros are few: `.TH` (title, section, date), `.SH` (a section heading), `.B` and `.I` (bold, italic), `.TP` (a tagged paragraph, used for the menu keys), `.PP` (a paragraph), `.RS`/`.RE` (indent), and `.EX`/`.EE` (an example block). The headings follow `man 7 man-pages`: NAME, SYNOPSIS, DESCRIPTION, MENU, FILES, EXIT STATUS, DIAGNOSTICS, EXAMPLES, BUGS, SEE ALSO. Read it straight from the file, without installing it:

```console
$ man -l docs/ose-character.1
OSE-CHARACTER(1)                 User Commands                 OSE-CHARACTER(1)

NAME
       ose-character - manage a small party of tabletop role-playing characters
...
```

The page documents the 14 menu keys, the save-file format and its ranges, the exit statuses (0, 1, and 70 in the debug build), and the messages the program prints. The **README** covers what the manual page does not: how to build, the stages of the project and the chapter that adds each, how the code is organised, and the limitations. It repeats, once and briefly, that the rules are the book's own simplified ones.

**A test for the documentation.** [`docs/check_docs.py`](../../projects/ose-character-manager/docs/check_docs.py) (run with `make test` in `docs/`) fails when the documentation and the program disagree. It checks that the page is valid roff (`groff -man -ww` is silent), that it has the standard sections, that **every key of the program's actual menu** (read by running the program) is documented under MENU, that all **12 keys of the save format** (read from the program's own `key_table` source) appear in the page, that the exit statuses are documented (0, 1, and 70 when this chapter was written; Chapter 26 added 2 and the command-line options, and the test grew with them), and that the README names the latest stages. I checked that the test works by deleting one menu key from a copy of the page: it failed, naming the missing key (`u`). Add a menu item to the program without documenting it and the same test fails.

## 23.10 Guided exercises: find it, then prove it

For each question, name the document, find the answer, and then **confirm it with a command or a one-line experiment**. Answers are in the solutions table; reading them first defeats the purpose.

1. Which register carries the **fourth** argument of a system call on x86-64? Why is it not `rcx`, the fourth register of the function-call convention? (Hint: the answer to the second part is in the Intel entry for `SYSCALL`.)
2. What is the value of `O_NONBLOCK`, written in decimal?
3. What are the first four bytes of every ELF file? Check them on a real executable.
4. How many bytes may a process write to a pipe atomically on Linux?
5. What must end the `argv` array when a program starts?
6. Which option of `llvm-mc` selects the machine to assemble for?
7. In a Makefile rule, what are `$@`, `$<`, and `$^`? Confirm with a four-line Makefile.
8. What is the system's page size, and which command reports it?
9. Which error does `write` return if a signal interrupts it before it has written anything?
10. In the Intel manual: which flags does `DIV` change? What happens when the divisor is zero? What are the opcode bytes of `INT3` and of `UD2`? Which registers does `SYSCALL` change besides `rax`?
11. You want a command that copies files and have forgotten its name. Which `man` command finds it?
12. For `getrandom`: its number, and the register that carries its `flags` argument.
13. **Find the lie.** [`lying-manual.1`](lying-manual.1) is a copy of the OSE manual page with **three false statements** planted in it. Find them by running the program, not by reading its source, and say for each what the true statement is.

## 23.11 Independent challenge

**Write a manual page for `copyfile`** (Chapter 21): `copyfile.1`, in roff, with at least NAME, SYNOPSIS, DESCRIPTION, EXIT STATUS, DIAGNOSTICS, EXAMPLES, and SEE ALSO. It must be **true**: every message the program can print should appear in DIAGNOSTICS, its exit statuses should be documented, and every example should be one you ran. Render it with `man -l copyfile.1` and check it is warning-free with `groff -man -ww -z copyfile.1`. Then write a ten-line script that checks one more claim of your page against the program, as `check_docs.py` does.

## 23.12 Broken program

There is no broken program this time, because in this chapter the thing that can be broken is the documentation. Exercise 13 is the diagnostic task: three statements are false, nothing crashes, and the only way to find them is to compare what the page says with what the program does. For each one, write the root-cause explanation as a sentence for the *author* of the page: which statement, what the program really does, and the experiment that shows it.

## 23.13 Documentation exercise

1. Read `man 7 man-pages` section "Sections of the manual pages", then find a manual page you have not used (for example `man 7 pipe` or `man 2 getrandom`) and list its headings. Which ones does it have that `ose-character.1` does not? Which would you add to `ose-character.1`?
2. The Intel manual, Volume 2, chapter 3, section 3.1 *Interpreting the Instruction Reference Pages*: find the explanation of `/digit`, `/r`, `ib`, and `REX.W` (the opcode column). Use it to predict the bytes of `mov rax, 1` (the Chapter 1 form `48 C7 C0 01 00 00 00`), then check with `bytes.sh`.
3. Open the GNU Make manual (online, or `info make` after installing `make-doc`) and find the chapter on *pattern rules*. Which automatic variable does the book's `%: %.o` rule use for the program name, and for the first prerequisite?
4. In `llvm-mc --help`, find the options for the output file type (`-filetype`), the include path (`-I`), and the symbol-definition option used in Chapters 14 and 15 (`--defsym`). Which one writes machine code with the instruction text as comments?

## 23.14 Summary

- Pick the **kind** of document by the kind of question: reference for exact facts, explanation for reasons, how-to for tasks.
- **Manual pages** are in sections (2 = system calls, 3 = library, 5 = formats, 7 = overviews). Find pages with `man -k`, read the headings that matter (SYNOPSIS, RETURN VALUE, ERRORS, NOTES), and remember a page for a system call describes the **C wrapper**.
- **Headers** hold the numbers: system call numbers, flag values (often octal), error numbers, limits.
- The **Intel manual** has one entry per instruction with a fixed layout: opcode table, operand encoding, description, operation, flags, exceptions. Learn the opcode notation (`/6`, `REX.W`) and you can predict the bytes.
- Facts are spread across documents: the number in a header, the registers in `man 2 syscall`, what `syscall` clobbers in the Intel manual.
- Documentation can be silent, vague, old, or wrong: check versions, find a second source, **run the smallest experiment**, write down the result.
- Document your own code at four levels (function contract, the *why* of a line, a README, a specification or manual page), and **make the documentation checkable** so it cannot silently rot.

## 23.15 Transfer

*Checked:* the code and results below come from the `ch23` files in [`reference/language-checks/`](../../../reference/language-checks/) (rerun with `make ch23`); tested with GCC 15.2, rustc 1.99.1, Zig 0.17.1, Python 3.14.4.

**C** relies on exactly what this chapter used: the **manual page** (`man 3 fopen` exists at `/usr/share/man/man3/fopen.3.gz`) and the **header** (`/usr/include/stdio.h` line 271 declares `extern FILE *fopen (const char *__restrict __filename, ...`). There is no standard in-source documentation tool; projects often use comments in a convention such as Doxygen (not installed here, so not tested).

**Python** puts the documentation *in* the program: the string right after `def` is the function's `__doc__`, and `help` / `pydoc` render it like a manual page. My `deposit` function's docstring appeared as `deposit(balance, amount) / Return balance + amount. / Raises ValueError if amount is negative ...`, and the built-in `len` has its own: `len(obj, /) / Return the number of items in a container.` An example written as `>>> deposit(100, 10)` followed by `110` is **run** by `python3 -m doctest`, which reported `1 passed`: documentation that fails when it becomes false.

**Rust** has documentation comments (`///` for the item that follows, `//!` for the enclosing module or crate) in Markdown. `rustdoc` turned mine into an HTML tree (`index.html`, `all.html`, `fn.deposit.html`), and the page contained `Return <code>balance + amount</code>`. The code inside a fenced code block (three backticks) in a doc comment is a **doctest**: `rustdoc --test` compiled and ran `assert_eq!(ch23_docs::deposit(100, 10), 110)` (`test ... ok`). When I changed the 110 to 111 it failed with `left: 110, right: 111`: the documented example had become false, and the tool said so.

**Zig** has the same two kinds of doc comment: `//!` for the file and `///` for a declaration. `zig build-lib -femit-docs` generated a documentation site (`index.html`, `main.js`, `main.wasm`, `sources.tar`), and a `test` block in the same file ran with `zig test` (`All 1 tests passed`).

The pattern across languages: documentation travels best **inside** the source, in a form a tool can extract (Python, Rust, Zig) and, in the best cases, **execute**. Assembly and C leave the documentation to separate files and conventions, and the discipline is yours: that is what the contract comment, the manual page, and `check_docs.py` of this chapter are for.

**OSE milestone:** the character manager has a user manual (`man -l docs/ose-character.1`), a README, and a test that fails if the manual drifts from the program's menu, save format, or exit statuses.
