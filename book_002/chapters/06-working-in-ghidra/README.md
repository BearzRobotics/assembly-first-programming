# Chapter 6 — Working in Ghidra

<!-- diagrams: 5 -->

**Prerequisites:** Book 2, Chapters 3 to 5 (identifying an executable, reading disassembly, reading C and C++), and [Book 1, Chapter 22](../../../book_001/chapters/22-debugging/README.md) (observe, hypothesize, test). You need Ghidra 12.2 and a JDK 25 (Chapter 2 and [Appendix B](../../appendices/B-ghidra-installation-and-workflow.md) of this book explain installing them).

**By the end of this chapter you can:**
- Create a Ghidra project, import a program, and say what the importer and the automatic analysis decided.
- Read a function in the Listing and in the Decompiler and explain what the decompiler's output leaves out.
- Record a hypothesis in the program database: rename, retype, comment, bookmark, define a structure and apply it.
- Follow cross-references, read a function's control-flow graph, and write the whole investigation down.
- Drive all of this from **scripts**, so that an investigation can be repeated, checked and shared.

Ghidra is a program that keeps a *database* about a binary. Everything you do in it (a rename, a comment, a type) is a change to that database, and the database is the real result of your work: the binary never changes. This chapter is about using it as such.

> **A note about what was run.** There is no desktop session on the machine this book is written on, so the chapter is built on Ghidra's **headless** mode and its scripting interface: everything marked as output below was produced by running a script against a real program, and is checked by the book's tests. Everything about windows, menus and keys comes from Ghidra's own documentation (the Cheat Sheet in the installation, `docs/CheatSheet.html`, and the help) and is labelled **(from the documentation, not run in a GUI)**. The headless scripts do exactly what the menu commands do: they call the same program-database operations.

## 6.1 Projects, programs, and the database

A Ghidra **project** is a directory that holds **programs**. A program is not your file: it is Ghidra's *database* about your file, created when you **import** it. The original bytes are copied into the database and never change; everything Ghidra learns and everything you add lives beside them.

```text
   project  ledger-project/               <- File > New Project  (Ctrl+N)   (from the documentation)
      |
      +-- program "ledger"                <- one import: bytes + analysis results + YOUR changes
      |        memory blocks   .text .rodata .data ...        (from the file's section headers)
      |        listing         instructions, data, labels, comments, bookmarks, references
      |        data types      the types Ghidra knows + the ones you define
      |        functions       name, signature, body (set of addresses), calling convention
      |
      +-- program "ledger-found"          <- another import of the same file, with your findings applied
```

Headless mode works on projects the same way. One command imports a file into a project (creating it if needed) and runs the automatic analysis; another runs a script on a program already in the project. This chapter's [`gh.sh`](gh.sh) wraps the two (read it: it is a short script around `analyzeHeadless`).

The sample is [`ledger`](samples/ledger.c): a small program that keeps four accounts and charges each a fee. **You are given only the stripped binary** (no symbols); the source is the answer key that lets the book check every claim. `make` builds it, imports it three times into the project (`ledger`, left untouched as the "before"; `ledger-raw`, imported *without* analysis; `ledger-found`, which gets your findings), and applies the findings to the last one.

Running it prints `alice (0f174dc3): fee 500, balance 4500` first, and four more lines.

<!-- expect: ./ledger | head -1 => alice (0f174dc3): fee 500, balance 4500 -->

> **Look it up.** The headless analyzer's options (`-import`, `-process`, `-noanalysis`, `-scriptPath`, `-postScript`, `-deleteProject`) are described in Ghidra's own *Headless Analyzer README*: `support/analyzeHeadlessREADME.html` in the installation. The `docs/GettingStarted.md` file in the installation explains projects and the tool window.

## 6.2 Import: what did the importer decide?

Before analysis starts the **importer** (Ghidra calls it a *loader*) has already made three decisions that everything else depends on: the **format** of the file, the **processor language** (instruction set, word size, endianness) and the **compiler specification** (the calling convention and data layout assumptions). The script [`ReProgramInfo.java`](ghidra-scripts/ReProgramInfo.java) prints them:

<!-- run: ./gh.sh run ledger ReProgramInfo | head -6 -->
```text
format:   Executable and Linking Format (ELF)
language: x86:LE:64:default
compiler: gcc
base:     00400000
endian:   little
functions: 18
```

`x86:LE:64:default` is a *language ID*: processor `x86`, little-endian, 64-bit, variant `default`. The compiler spec `gcc` says to expect the System V conventions of Book 1, Chapter 9. If the importer guesses wrong (a raw firmware image has no header to tell it anything) every later step is wrong, so **check this first**. The base address is `0x400000`, which is where this non-PIE executable asks to be loaded. The memory blocks follow the file's *sections*:

<!-- run: ./gh.sh run ledger ReProgramInfo | grep -E '^block \.(text|rodata|data|bss) ' -->
```text
block .text      00401060-004012b8 r-x
block .rodata    00402000-00402073 r--
block .data      00404020-0040409f rw-
block .bss       004040a0-004040a7 rw- (uninitialized)
```

Code is in `.text` (read and execute, not write); constants and string literals are in `.rodata` (read-only); `.data` is writable initialized data; `.bss` is writable and *uninitialized* (no bytes in the file: Ghidra marks it so).

## 6.3 Automatic analysis: what ran, and what it added

```text
   file bytes ──► loader ──────────► analyzers ───────────────────► program database ──► Listing, Decompiler,
                  format, language,   disassemble, find functions,        ▲                 xrefs, graph, scripts
                  base address        strings, references, names          │
                                                  your renames, types, comments, bookmarks
```

After the import Ghidra runs a set of **analyzers**: small passes that disassemble code, create functions, find strings and references, and name things. In headless mode they run unless you say `-noanalysis`. The names of the ones that ran on this program (the script [`analyzers.sh`](analyzers.sh) lists them from Ghidra's own timing table; the times vary, so it prints only the names):

<!-- run: ./analyzers.sh ledger -->
```text
Apply Data Archives
ASCII Strings
Call Convention ID
Call-Fixup Installer
Create Address Tables
Create Function
Data Reference
Decompiler Switch Analysis
Demangler GNU
Disassemble
Disassemble Entry Points
DWARF
ELF Scalar Operand References
Embedded Media
External Entry References
Function ID
Function Start Pre Search
Function Start Search
Function Start Search After Code
Function Start Search After Data
GCC Exception Handlers
Non-Returning Functions - Discovered
Non-Returning Functions - Known
Reference
Shared Return Calls
Source Language Support
Stack
Subroutine References
Subroutine References - One Time
Variadic Function Signature Override
x86 Constant Reference Analyzer
```

<!-- expect: ./analyzers.sh ledger | wc -l => 31 -->

You do not need to know all 31. Three matter at once. **Disassemble** and **Disassemble Entry Points** turn bytes into instructions, starting from the entry point and following calls and jumps (this is *recursive descent*: it only reaches code that something reaches). **Function Start Search** finds code that nothing seems to reach, by looking for the byte patterns that start functions. **ASCII Strings** defines the strings in the data. What did they add? Compare the program imported *without* analysis (`ledger-raw`) with the analyzed one (`ledger`). First the functions, with their address, their size in bytes and their name:

<!-- run: ./gh.sh run ledger-raw ReListFunctions -->
```text
00401000     1 _DT_INIT
00401060     1 entry
00401110     1 _FINI_0
00401140     1 _INIT_0
004012bc     1 _DT_FINI
00405000     1 __libc_start_main
00405008     1 puts
00405018     1 __printf_chk
```

<!-- run: ./gh.sh run ledger ReListFunctions -->
```text
00401000    27 _DT_INIT
00401020    12 FUN_00401020
00401030     6 puts
00401040     6 __printf_chk
00401060    38 entry
004010a0    31 FUN_004010a0
004010d0    49 FUN_004010d0
00401110    32 _FINI_0
00401140     6 _INIT_0
00401160    62 FUN_00401160
0040119e    47 FUN_0040119e
004011cd    83 FUN_004011cd
00401220   153 FUN_00401220
004012bc    13 _DT_FINI
00405000     1 __libc_start_main
00405008     1 puts
00405010     1 __gmon_start__
00405018     1 __printf_chk
```

Without analysis Ghidra knew **8** functions (the entry point, a few start-up routines named from the ELF dynamic section such as `_DT_INIT`, and three imports). With it, **18**: the four functions of the program itself (`FUN_00401160`, `FUN_0040119e`, `FUN_004011cd` and `FUN_00401220`), the C runtime's start-up routines (`FUN_004010a0`, `FUN_004010d0`, `_FINI_0`, `_INIT_0`), two PLT stubs, and the imports. The count of defined strings went from 36 to 45.

<!-- expect: ./gh.sh run ledger-raw ReListFunctions | wc -l => 8 -->
<!-- expect: ./gh.sh run ledger ReListFunctions | wc -l => 18 -->
<!-- expect: ./gh.sh run ledger-raw ReListStrings | wc -l => 36 -->
<!-- expect: ./gh.sh run ledger ReListStrings | wc -l => 45 --> The lesson is not the numbers but the shape: **analysis adds, and it can be wrong, and you can run it again** (on a selection or on the whole program) after you tell Ghidra something it did not know.

## 6.4 The Listing, names, and what a stripped binary leaves

The **Listing** is the disassembly view. Everything in it is an *address*, with an optional *label*, the instruction or data there, and *comments*. In a stripped binary there are no names for the program's own functions, so Ghidra makes them up from the address: **`FUN_00401160`** is a function at `0x401160`, **`DAT_00404040`** is data at `0x404040`, **`LAB_`** a label inside a function, **`entry`** the program's entry point. Names that are not made up come from tables the file still has: `puts` and `__printf_chk` from the dynamic symbol table, `_DT_INIT` from the dynamic section. In the listing above, the four unnamed functions of the program are at `0x401160`, `0x40119e`, `0x4011cd` and `0x401220`.

**Which is `main`?** The entry point `entry` (0x401060) does not call `main` by name. It passes an address to `__libc_start_main` (Book 1, Chapter 10); Ghidra has no way to tell which function is `main` unless it recognizes that pattern. Here it did not: `main` is the function at `0x401220`, the biggest one (153 bytes), the one that calls the others. Recognizing `main` from the way `entry` hands it over is the first thing you do in every stripped program.

## 6.5 The Decompiler, and what it leaves out

The **Decompiler** turns the instructions of one function into C-like code. It is the view you will use most, and you must know what it cannot do. Here is the source of `apply_fee` (the answer key) and, after it, what Ghidra makes of the function at `0x4011cd` straight after analysis:

<!-- listing: samples/ledger.c:30-43 -->
```c
__attribute__((noinline)) int apply_fee(account_t *a, int percent)
{
    if (a->flags & 1) {
        puts("Account frozen");
        return -2;
    }
    int fee = a->balance * percent / 100;
    if (a->balance < fee) {
        puts("Insufficient funds");
        return -1;
    }
    a->balance -= fee;
    return fee;
}
```

<!-- run: ./gh.sh run ledger ReDecompile 0x4011cd -->
```text
int FUN_004011cd(long param_1,int param_2)

{
  int iVar1;
  int iVar2;

  if ((*(byte *)(param_1 + 8) & 1) == 0) {
    iVar1 = *(int *)(param_1 + 4);
    iVar2 = (param_2 * iVar1) / 100;
    if (iVar1 < iVar2) {
      puts("Insufficient funds");
      iVar2 = -1;
    }
    else {
      *(int *)(param_1 + 4) = iVar1 - iVar2;
    }
  }
  else {
    puts("Account frozen");
    iVar2 = -2;
  }
  return iVar2;
}
```

The decompiler **got the logic exactly right**: a test of a bit, the early returns, the division by 100 (the instruction sequence is a multiplication by a magic number: see [Chapter 7](../07-recognizing-compiler-output/README.md)), the comparison. What it **lost**:
- **Names.** The function is `FUN_004011cd`; the parameters are `param_1` and `param_2`; the locals `iVar1` and `iVar2` (the name encodes the type: `i` for int, `p` for pointer, `u` for unsigned, `l` for long, plus `Var` and a number).
- **The structure.** `param_1 + 8` and `param_1 + 4` are fields, but Ghidra does not know there is a structure. `*(byte *)(param_1 + 8) & 1` is `a->flags & 1`, and `long param_1` is a pointer that the decompiler could only call a `long`.
- **Types and `const`.** `if (iVar1 < iVar2)` hides that these are signed 32-bit integers; whether a value is signed or unsigned is something the machine code only shows through *which instruction was used* (`jl` against `jb`).
- **Things the compiler removed.** The source says `a->balance * percent`; Ghidra shows `percent * balance`. The order is the compiler's. The variable `fee` is `iVar2`, but `iVar2` is also reused as the return value.

**Rule 1 of reading the decompiler: it is a hypothesis generator.** It is usually right about control flow and arithmetic and usually has nothing to say about intent. Treat every name and type in it as unconfirmed until you have a reason.

## 6.6 Recording a hypothesis: rename, retype, comment

The skill that makes Ghidra useful is **writing down what you believe in the database**, so that the next decompilation is more readable, and so that you can see when a belief makes the code *less* sensible (which means it was wrong). There are four kinds of record.

**Rename a function** (`L` on its name; *Rename Function* in the context menu: from the documentation). In a script: [`ReRename.java`](ghidra-scripts/ReRename.java). **Set a signature** (the return type, parameter names and types): [`ReSignature.java`](ghidra-scripts/ReSignature.java) takes a C declaration; in the Decompiler you press `Ctrl+L` on a variable to retype it (documentation). **Add a comment**: a *plate* comment is a banner above a function, a *pre* comment goes above an instruction, an *EOL* comment at the end of its line ([`ReComment.java`](ghidra-scripts/ReComment.java)). **Bookmark** a place to come back to ([`ReBookmark.java`](ghidra-scripts/ReBookmark.java)).

The investigation of `ledger` as a script. Each line is one hypothesis, and with it Ghidra's description of the program becomes ours:

<!-- listing: findings.sh:1-23 -->
```bash
#!/bin/bash
# findings.sh PROGRAM - the investigation of ledger, as a script: everything we concluded about it, written into the Ghidra
# program database (names, signatures, a structure, data, comments, a bookmark). Run it on a fresh import:  ./findings.sh ledger-found
# Each line is one hypothesis. Re-running it is harmless: the same facts are written again.
set -e
cd "$(dirname "$0")"
P=${1:-ledger-found}
g() { ./gh.sh run "$P" "$@" >/dev/null; }
g ReStruct account_t 24 "0:uint:id:1 4:int:balance:1 8:ushort:flags:1 10:char:name:12"   # 6.7: the record (24 bytes with padding)
g ReRename 0x401160 checksum                                                                # 6.6: names
g ReRename 0x40119e find_account
g ReRename 0x4011cd apply_fee
g ReRename 0x401220 main
g ReSignature 0x401160 "unsigned int checksum(char * s)"                                    # 6.6: types
g ReSignature 0x40119e "account_t * find_account(unsigned int id)"
g ReSignature 0x4011cd "int apply_fee(account_t * a, int percent)"
g ReSignature 0x401220 "int main(void)"
g ReData 0x404040 accounts account_t 4                                                      # 6.7: what the bytes are
g ReData 0x402060 ids uint 5
g ReComment plate 0x4011cd "apply_fee(a, percent): charges percent% of the balance. -2 if frozen, -1 if it cannot pay, else the fee."
g ReComment eol 0x4011d1 "flags & 1: the frozen bit"
g ReComment eol 0x4011e0 "imul by 0x51eb851f then sar 37: this is x / 100 (Chapter 7)"
g ReBookmark 0x4011cd Investigation "fee rounds toward zero: ask what happens with a negative balance"
```

The result, the same function decompiled in `ledger-found`:

<!-- run: ./gh.sh run ledger-found ReDecompile apply_fee -->
```text
/* apply_fee(a, percent): charges percent% of the balance. -2 if frozen, -1 if it cannot pay, else
   the fee. */

int apply_fee(account_t *a,int percent)

{
  int iVar1;
  int iVar2;

  if ((a->flags & 1) == 0) {
    iVar1 = a->balance;
    iVar2 = (percent * iVar1) / 100;
    if (iVar1 < iVar2) {
      puts("Insufficient funds");
      iVar2 = -1;
    }
    else {
      a->balance = iVar1 - iVar2;
    }
  }
  else {
    puts("Account frozen");
    iVar2 = -2;
  }
  return iVar2;
}
```

Compare with the decompilation before. `a->flags & 1`, `a->balance`: the function reads like the source, and **that is evidence**: Ghidra accepted the structure at offsets 4 and 8 and the expressions came out as field accesses, with no casts left over. If a type had been wrong, the output would have shown it (a cast, a strange offset, an unnatural expression). The caller improves too:

<!-- run: ./gh.sh run ledger-found ReDecompile main -->
```text
int main(void)

{
  int iVar1;
  int iVar2;
  uint uVar3;
  account_t *a;
  long lVar4;

  lVar4 = 0;
  do {
    uVar3 = ids[lVar4];
    a = find_account(uVar3);
    if (a == (account_t *)0x0) {
      __printf_chk(2,"%u: no such account\n",uVar3);
    }
    else {
      iVar2 = apply_fee(a,10);
      iVar1 = a->balance;
      uVar3 = checksum(a->name);
      __printf_chk(2,"%s (%08x): fee %d, balance %d\n",a->name,uVar3,iVar2,iVar1);
    }
    lVar4 = lVar4 + 1;
  } while (lVar4 != 5);
  return 0;
}
```

`find_account(ids[i])`, `apply_fee(a, 10)`, `checksum(a->name)`: three renames, a structure and an array, and `main` is now a page of code that explains itself. The names `ids` and `accounts` are labels on data (§6.7). Look also at one thing the decompiler **cannot** know: the strings. `"%s (%08x): fee %d, balance %d\n"` tells you the arguments (`a->name`, a checksum in hex, `iVar2`, `iVar1`) in the order printed: **format strings are the best documentation a program contains.**

## 6.7 Structures and data

Every pointer you see used as `param + 4` is asking for a structure. Ghidra stores structures in the **Data Type Manager** (*Window > Data Type Manager*; documentation). In a script, [`ReStruct.java`](ghidra-scripts/ReStruct.java) defines one: a name, a size, and a list of `offset:type:name:count`. It prints the layout it built:

<!-- run: ./gh.sh run ledger-found ReStruct account_t 24 "0:uint:id:1 4:int:balance:1 8:ushort:flags:1 10:char:name:12" -->
```text
defined /account_t size 24
  offset  0 size  4 uint id
  offset  4 size  4 int balance
  offset  8 size  2 ushort flags
  offset 10 size 12 char[12] name
```

Where did the numbers come from? From the **evidence** (and one guess, flagged below): `param_1 + 4` read as an `int` and compared (balance); `*(byte*)(param_1 + 8) & 1` (a bit test: flags: the code reads one byte at +8, so the *size* of two bytes is a guess, which the compiler's layout below will confirm), and the data at +10 is a string passed to `checksum` and to `printf("%s")`: the name. The first four bytes, `*piVar2 == param_1`, are what `find_account` compares to its argument: the id. The size of 24 comes from the stride in `find_account`: `piVar2 + 6` is six 4-byte steps per element, 24 bytes. The compiler pads the record's 22 bytes of fields to 24 so that every element's `id` is 4-byte aligned (Book 1, Chapter 12). How do we know the guess is right? The C compiler can tell us. [`offsets.c`](samples/offsets.c) prints what it chose for the original structure:

<!-- run: ./offsets -->
```text
sizeof(account_t) = 24
id      offset 0 size 4
balance offset 4 size 4
flags   offset 8 size 2
name    offset 10 size 12
```

```text
   account_t (24 bytes)
   offset  0         4         8    10                   22  24
           +---------+---------+----+--------------------+---+
           |   id    | balance |flags|      name[12]     | . |   . = 2 bytes of padding
           +---------+---------+----+--------------------+---+
             uint      int      ushort     char[12]
```

The layouts agree. Next, **say what the bytes are**. `ReData.java` puts a label and a type on an address: `accounts` is four `account_t` at `0x404040` (96 bytes), `ids` is five `uint` at `0x402060`. That is why `main` reads `ids[lVar4]` and `find_account` returns `accounts + iVar1`, rather than `&DAT_00404040`.

## 6.8 Cross-references

Almost every question you ask about a binary is a question about **cross-references** (*xrefs*): who calls this function, who reads this variable, where is this string used. Ghidra records a reference from an instruction to an address with a *type* (a call, a read, a write, a jump, a data reference). In the GUI you ask for *References > Show References to* on any address (documentation); in a script, [`ReXrefs.java`](ghidra-scripts/ReXrefs.java) prints them with the function that contains each reference:

<!-- run: ./gh.sh run ledger ReXrefs 0x4011cd -->
```text
1 references to 004011cd
0040124f UNCONDITIONAL_CALL     in FUN_00401220
```

One caller, in the function at `0x401220` (`main`), by an unconditional call. Who reads the table of accounts?

<!-- run: ./gh.sh run ledger ReXrefs 0x404040 -->
```text
3 references to 00404040
0040119e DATA                   in FUN_0040119e
004011a8 READ                   in FUN_0040119e
004011c4 DATA                   in FUN_0040119e
```

All three references are in the function at `0x40119e`: it is the only function that touches the table. That is how you find what a function is *for*: the data it uses. And for a string:

<!-- run: ./gh.sh run ledger ReXrefs 0x402013 -->
```text
1 references to 00402013
0040120f PARAM                  in FUN_004011cd
```

`"Insufficient funds"` (at `0x402013`) is used by exactly one function, the one at `0x4011cd` (`PARAM`: the address is passed as an argument), so that function prints it and is the one that decides whether a fee can be paid. The method, in five words: **start from strings, end at functions.**

## 6.9 The function graph

The **Function Graph** (*Window > Function Graph*; documentation) draws a function as boxes (basic blocks: straight-line code ending in a jump or return) and arrows (the jumps). It is the best view of the shape of a function, and a script can print the same facts as text. [`ReBlocks.java`](ghidra-scripts/ReBlocks.java) lists the blocks of a function and where each goes:

<!-- run: ./gh.sh run ledger ReBlocks FUN_004011cd -->
```text
8 basic blocks in FUN_004011cd
block 004011cd-004011d6 -> 004011d7 (FALL_THROUGH) 004011fe (CONDITIONAL_JUMP)
block 004011d7-004011f3 -> 004011f4 (FALL_THROUGH) 0040120f (CONDITIONAL_JUMP)
block 004011f4-004011f8 -> 004011f9 (FALL_THROUGH)
block 004011f9-004011fd ->
block 004011fe-00401207 -> 00401030 (UNCONDITIONAL_CALL) 00401208 (FALL_THROUGH)
block 00401208-0040120e -> 004011f9 (UNCONDITIONAL_JUMP)
block 0040120f-00401218 -> 00401030 (UNCONDITIONAL_CALL) 00401219 (FALL_THROUGH)
block 00401219-0040121f -> 004011f9 (UNCONDITIONAL_JUMP)
```

Eight blocks. Draw it; nothing is quicker than a picture:

```text
                 +-----------------------------+
                 | 4011cd  test flags & 1      |
                 +-----------------------------+
              not frozen |           | frozen (jne)
                         v           v
   +---------------------------+   +--------------------------+
   | 4011d7  fee = balance*pct |   | 4011fe  puts("Account    |
   |         / 100; compare    |   |         frozen")         |
   +---------------------------+   +--------------------------+
      fee fits |      | jl: cannot pay          | falls through
               v      v                          v
   +-----------+  +-------------------+   +-------------------+
   | 4011f4    |  | 40120f  puts      |   | 401208  eax = -2  |
   | balance   |  | ("Insufficient    |   +-------------------+
   |  -= fee   |  |  funds")          |             | jmp
   +-----------+  +-------------------+             |
        |                  | falls through          |
        |                  v                        |
        |         +-------------------+             |
        |         | 401219  eax = -1  |             |
        |         +-------------------+             |
        | falls            | jmp                    |
        v                  v                        v
   +--------------------------------------------------------+
   | 4011f9  add rsp,8 ; ret      the single exit           |
   +--------------------------------------------------------+
```

(The `4011f4` block falls straight into the exit block `4011f9`; the other two reach it by `jmp`.) Three paths, three results (`fee`, `-1`, `-2`), one exit. Whenever a function has a single `ret` and several `mov eax, constant` blocks that jump to it, it is returning status codes.

## 6.10 Writing the investigation down

A database full of findings is not a report. [`ReReport.java`](ghidra-scripts/ReReport.java) prints the functions with their signatures and comments, which is the skeleton of one:

<!-- run: ./gh.sh run ledger-found ReReport | sed -n '10,16p' -->
```text
00401160 uint checksum(char * s)
0040119e account_t * find_account(uint id)
004011cd int apply_fee(account_t * a, int percent)
    plate: apply_fee(a, percent): charges percent% of the balance. -2 if frozen, -1 if it cannot pay, else the fee.
    004011d1: flags & 1: the frozen bit
    004011e0: imul by 0x51eb851f then sar 37: this is x / 100 (Chapter 7)
00401220 int main(void)
```

And the bookmarks (*Window > Bookmarks*, `Ctrl+B`; documentation):

<!-- run: ./gh.sh run ledger-found ReBookmark -->
```text
1 bookmarks
004011cd Note  Investigation fee rounds toward zero: ask what happens with a negative balance
```

A report template that you can use from now on (Book 2's Appendix keeps a copy):

```text
   TARGET      file, size, SHA-256, how obtained          QUESTION   what you are trying to find out
   ENVIRONMENT tool versions (Ghidra 12.2, gdb, ...)      PROJECT    project name, program names, the findings script
   FINDINGS    one line each: address, name, what it does, EVIDENCE (xref, string, decompilation, a test)
   OPEN        what you do not know yet                   REPRODUCE  the commands that rebuild this database
```

The most valuable habit: keep your findings as a **script** (like `findings.sh`), not only in the database. A script can be re-run on a new version of the target, reviewed by someone else, and checked in version control. The database is a cache of it.

## 6.11 When not to trust the decompiler

Two functions of [`bits.c`](samples/bits.c), stripped. One returns the bit pattern of a `float` (the *bits*, not the number converted to an integer); the other reports whether a `char` is negative. Ghidra's decompiler, for the first function (at `0x401126`) and the second (at `0x40112b`):

<!-- run: ./gh.sh run bits ReDecompile 0x401126 -->
```text
undefined4 FUN_00401126(undefined4 param_1)

{
  return param_1;
}
```

<!-- run: ./gh.sh run bits ReDecompile 0x40112b -->
```text
uint FUN_0040112b(char *param_1)

{
  return (uint)(int)*param_1 >> 0x1f;
}
```

The first says: *take one 4-byte argument and return it*. An identity function. It is a faithful description of the **registers the decompiler thought were involved** and a wrong description of the function. The argument is a `float`, which on this machine is passed in `xmm0`, not in the integer register `edi`; the function moves it to `eax`, which is where an integer result goes. The decompiler has no idea there is a floating-point value, so what it shows is a function that returns its input. Check against the disassembly and against the machine:

```text
   the decompiler's picture:           the machine:
       param_1 ----> return                xmm0 (a float: 1.5) --movd--> eax (the same 32 bits: 0x3fc00000)
```

<!-- run: gdb -batch -ex 'break *0x401126' -ex run -ex 'p $xmm0.v4_float[0]' -ex stepi -ex 'p/x $eax' ./bits 2>&1 | grep '^\$' -->
```text
$1 = 1.5
$2 = 0x3fc00000
```

On entry `xmm0` holds the float 1.5; after the `movd` instruction `eax` holds `0x3fc00000`, the IEEE-754 representation of 1.5. The second function is not wrong, only hard to read: `(uint)(int)*param_1 >> 0x1f` is "the top bit of the sign-extended byte", which is the sign. **Rule 2: when something looks too simple, read the instructions.** The decompiler reasons about integer registers and the stack; it does not always see the floating-point or vector registers or the effect of an instruction's flags. Chapter 7 shows what optimized code does to it: it describes what the compiler made, not what the programmer wrote.

## 6.12 Ghidra in the GUI (from the documentation, not run in a GUI)

All of the above was done with scripts. At the keyboard the same operations have these shortcuts, from the Ghidra Cheat Sheet (`docs/CheatSheet.html` in the installation):

| To do | Key | Where (menu) |
|---|---|---|
| Rename a function or label | `L` | context menu > Rename |
| Rename a variable in the Decompiler | `L` | context menu > Rename Variable |
| Retype a variable | `Ctrl+L` | context menu > Retype Variable |
| Define data (type) | `T` | context menu > Data |
| Make an array / pointer | `[` / `P` | context menu > Data |
| Create a structure from a selection | `Shift+[` | context menu > Data > Create Structure |
| Go to an address or label | `G` | Navigation > Go To |
| Show references to | | context menu > References > Show References to |
| Decompiler window | `Ctrl+E` | Window > Decompile |
| Bookmarks | `Ctrl+B` | Window > Bookmarks |
| Search for strings | | Search > For > Strings |
| Function graph, Data Type Manager, Symbol Tree, Memory Map, Script Manager | | Window menu |

<!-- expect: grep -o 'Retype Variable' "${GHIDRA_INSTALL_DIR:-/stuff/tools/ghidra}/docs/CheatSheet.html" | head -1 => Retype Variable -->

For learning the interface from the source, the installation includes the Ghidra Beginner course (`docs/GhidraClass/Beginner/Introduction_to_Ghidra_Student_Guide.html`), and Ghidra's online help (the Help menu) documents every window.

## 6.13 Guided exercises

Build: `make`. [`check_ch06.py`](../../exercises/solutions/ch06/check_ch06.py) re-derives every answer.

1. **What does analysis add?** List the functions of `ledger-raw` and `ledger`. Which functions exist only after analysis? Which of them are the program's own code?
2. **Strings to functions.** For each string literal the program prints, use cross-references to find the function that uses it. Then check your table against the source.
3. **What is `FUN_00401160`?** Read its decompilation. Name it, say what algorithm it is, and *prove* it with a program of your own that computes the same values the ledger prints.
4. **Build the structure from the evidence only.** Without looking at `account.h`, write the `account_t` layout from what the decompilation of `find_account` and `apply_fee` shows, and compare it with what the C compiler says.
5. **Draw the graph.** Draw the control-flow graph of `apply_fee` from `ReBlocks`. How many paths reach the exit block?
6. **Distrust a decompilation.** Show, with the debugger, what the function at `0x401126` of `bits` really does.

## 6.14 Independent challenge

[`vault`](samples/vault.c) (stripped) takes a key on the command line and says `Access granted` or `Access denied`. **Without opening the source**, find out what makes a key valid and give one valid key. Your answer is an investigation report ([§6.10](#510-writing-the-investigation-down)): the rules you found (with the address of each check), the evidence (the decompilation, a test), your findings as a script, and a key that the program accepts.

## 6.15 Documentation exercise

The Ghidra API javadoc is in the installation (`docs/GhidraAPI_javadoc.zip`). Find `createBookmark` (a method of `FlatProgramAPI`, which `GhidraScript` inherits). What does it say happens when a bookmark already exists at the address? Verify by creating two bookmarks with different categories at one address and listing them.

## 6.16 Summary

- A Ghidra program is a database about a binary; your findings are changes to it, and the best way to keep them is a script that can be re-run.
- Check what the importer chose (format, language, compiler spec) before anything else.
- Analysis adds functions, strings, references and names. It can be wrong, it can be run again, and in a stripped binary the program's own functions are `FUN_<address>`.
- The decompiler is right about control flow and arithmetic and silent about names, types and intent; it can be misled (as with `float_bits`). Rename, retype and define structures from evidence, and treat a cast or a strange offset in the output as a sign that a belief is wrong.
- Cross-references answer "who uses this": start from strings and data, end at functions. The graph shows a function's shape.
- Write it down: names, signatures, comments, bookmarks, then a report.

## 6.17 What to carry forward

Chapters 8 to 14 use exactly this workflow on larger programs: static analysis (Chapter 8) is this chapter at scale, dynamic analysis (Chapter 9) is how you test the beliefs that you record here, and recovering functions and data structures (Chapters 11 and 12) are the skills of §6.6 and §6.7.
