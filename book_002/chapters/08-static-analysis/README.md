# Chapter 8 — Static Analysis

<!-- diagrams: 3 -->

**Prerequisites:** Book 2, Chapters 3 to 7 ([identifying an executable](../03-identifying-an-executable/README.md), [reading disassembly](../04-reading-disassembly/README.md), [Ghidra](../06-working-in-ghidra/README.md), [compiler output](../07-recognizing-compiler-output/README.md)). The tools: `identify.py` from Chapter 3, `findmain.py` from Chapter 4, `ghidra.sh`-style headless Ghidra from Chapter 6. Book 1's [calling convention](../../../book_001/appendices/C-registers-flags-abi.md) is used throughout.

**By the end of this chapter you can:**
- Take a program you have never run and answer five questions about it from the file alone: *what is it, what does it depend on, what does it say, where does it start, and what does each part do*.
- Read a program's **imports** as a list of capabilities, and its **strings** as a list of clues, and say what neither can tell you.
- Go from a string to the function that uses it, from `_start` to `main`, and from `main` to the functions it calls, in a program with no names.
- Find the functions a call graph cannot reach (the ones called through pointers) by looking at what is passed to library functions.
- Write the result as a **findings file**: hypotheses, evidence, confidence, and how each will be tested. Chapter 9 tests this chapter's findings by running the program.

**Static analysis** is the study of a program *without running it*. Its great virtue is safety and completeness: nothing executes, so nothing can go wrong, and you can see every path, including the ones no ordinary run would take. Its limit is that it sees only what is written down: a program that decides at run time which code to call, or builds the code it will run, hides from it. This chapter builds the habit of the first half of the investigation loop of [Chapter 1](../01-what-is-reverse-engineering/README.md): *observe, hypothesize, predict*. Dynamic analysis ([Chapter 9](../09-dynamic-analysis-with-gdb/README.md)) does *test* and *document*.

> **How this chapter was checked.** Everything shown as output was produced by the command above it, on the machine that built this book, and `make test` runs every one again and compares. Ghidra was used in its headless mode ([Chapter 6](../06-working-in-ghidra/README.md) explains why); the scripts are in `ghidra-scripts/`. Addresses and sizes depend on gcc 15.2.0 and Ghidra 12.2, which the chapter pins: a different compiler gives a different binary and the text fails its test on purpose.

## 8.1 Five questions

Static analysis is not a tool but an order of questions. Each answer narrows the next, and each can be answered without running anything.

```text
   1. WHAT IS IT?            file type, architecture, linking, stripped?, compiler      Chapter 3: identify.py
              |
   2. WHAT DOES IT NEED?     libraries, imported functions = capabilities               imports.py, readelf -d
              |
   3. WHAT DOES IT SAY?      strings: messages, formats, file names, options            strings, Ghidra
              |
   4. WHERE DOES IT START?   _start -> main -> the functions main calls                 findmain.py, call graph
              |
   5. WHAT DOES EACH PART DO?   the hypothesis for each function, with its evidence     decompiler, xrefs, findings file
              |
              +--> predictions  ("if this is true, then running it with X must print Y")  -> Chapter 9
```

We practise on a small program first, a lab named `tally`, so that every step can be seen whole, and then on the case study ([curl 8.23.0](../../case-study/README.md), the stripped build) so that the steps are seen at the scale of real software. The source of `tally` is withheld until §8.7: you work from the binary, as you would in the field.

## 8.2 Lab 1: `tally`, questions 1 to 3

`make` builds `out/tally-stripped` (and an unstripped `out/tally`, which we leave alone for now). Question 1:

<!-- run: python3 -I ../03-identifying-an-executable/identify.py out/tally-stripped -->
```console
$ python3 -I ../03-identifying-an-executable/identify.py out/tally-stripped
out/tally-stripped
  format:    ELF, 64-bit, little-endian
  machine:   x86-64
  kind:      PIE executable
  linking:   dynamic (interpreter /lib64/ld-linux-x86-64.so.2; needs libc.so.6)
  symbols:   stripped (no .symtab)
  compiler:  GCC: (Ubuntu 15.2.0-16ubuntu1) 15.2.0
  build-id:  present (20 bytes)
  entropy:   2.1 bits per byte
  packed:    no
```

A small, dynamically linked, position-independent program, built by GCC, with no symbol table. *What does it need?* Not the library list, which is only `libc.so.6`, but the **functions** it imports from it:

<!-- run: python3 -I imports.py out/tally-stripped -->
```console
$ python3 -I imports.py out/tally-stripped
out/tally-stripped: 13 imported functions
  files        fgets fopen fwrite
  processes    exit
  environment  getenv
  text         fprintf printf qsort sscanf strcmp strcpy strtol
  other        perror
```

`imports.py` reads the dynamic symbol table (`nm -D --undefined-only`) and sorts the names into groups by what they let a program do. Read it as a short biography. It opens a file and reads lines (`fopen`, `fgets`), takes numbers from text (`sscanf`, `strtol`), sorts something (`qsort`), reads **an environment variable** (`getenv`), prints, and can end early with `exit`. It cannot talk to a network, start another program or create a file: those imports are not there, and a program that is linked dynamically cannot call a library function it has not imported. (That last sentence has exceptions, and §8.9 lists them.)

Question 3, what does it say?

<!-- run: strings -a out/tally-stripped | grep -nE 'tally|%|TALLY|best|audit|usage' -->
```console
$ strings -a out/tally-stripped | grep -nE 'tally|%|TALLY|best|audit|usage'
39:tally
40:%23s %d
41:best %d of %d scores:
42:%d. %s %d
43:TALLY_AUDIT
44:audit: read %d, skipped %d
45:usage: tally [-q] [-t N] [FILE]
```

<!-- expect: strings -a out/tally-stripped | grep -cE 'tally|%|TALLY|best|audit|usage' => 7 -->
Seven strings are the program's own, and between them they describe most of its behaviour. `usage: tally [-q] [-t N] [FILE]` is the command line: two options and an optional file. `%23s %d` is a **format string for reading** (`sscanf`), and a format string is a tiny description of a data layout: a word of at most 23 characters, then a decimal number, so the input is lines of `name score`. `best %d of %d scores:` and `%d. %s %d` are what it prints: a header and numbered lines. `TALLY_AUDIT` together with the import `getenv` is a **hidden control**: an environment variable that is not in the usage text, and `audit: read %d, skipped %d` is what it enables. Nothing here was run.

## 8.3 Lab 1: questions 4 and 5

Where does it start? The kernel runs `_start`, which hands `main` to the C library ([Chapter 4](../04-reading-disassembly/README.md)):

<!-- run: python3 -I ../04-reading-disassembly/findmain.py out/tally-stripped -->
```console
$ python3 -I ../04-reading-disassembly/findmain.py out/tally-stripped
entry point 0x1200; main is at 0x12f4
```

These are addresses in the *file*. Ghidra loads a position-independent program 0x100000 higher, so `main` is, for Ghidra, at `0x1012f4`. (`keymap.py` and the next sections use both kinds; §8.8 has a diagram.) Ghidra's automatic analysis does not find `main` in these programs, so we tell it: the first act of a hypothesis recorded in the database.

<!-- run: ./gh.sh run tally-stripped ReDefineFunction 0x1012f4 main -->
```console
$ ./gh.sh run tally-stripped ReDefineFunction 0x1012f4 main
001012f4 716 main
```

`ReDefineFunction` is one of this chapter's scripts: "there is a function here; call it `main`". Now the call graph, one level deep: which functions does `main` call?

<!-- run: ./gh.sh run tally-stripped ReCallGraph 0x1012f4 1 -->
```console
$ ./gh.sh run tally-stripped ReCallGraph 0x1012f4 1
001012f4 716 main
  00101120 10 getenv [import]
  00101130 10 __isoc23_sscanf [import]
  00101140 10 qsort [import]
  00101150 10 __stack_chk_fail [import]
  00101160 10 fgets [import]
  00101170 10 strcmp [import]
  00101180 10 __isoc23_strtol [import]
  00101190 10 __strcpy_chk [import]
  001011a0 10 __printf_chk [import]
  001011b0 10 fopen [import]
  001011c0 10 perror [import]
  001011d0 10 exit [import]
  001011e0 10 fwrite [import]
  001011f0 10 __fprintf_chk [import]
```

Everything `main` calls is an import, and the list is the same as §8.2's, which is a consistency check on our reading: `main` is where all of the program's behaviour is. Notice what is **not** on this list: a comparison function for `qsort`, and anything that prints the usage text and stops (it is just `fwrite` and `exit`). We will find the first in §8.7. Ghidra's decompiler shows the shape of `main`; here are only the lines that mention a library call:

<!-- run: ./gh.sh run tally-stripped ReDecompile 0x1012f4 | grep -E 'strcmp|fwrite|exit|getenv|fopen' -->
```console
$ ./gh.sh run tally-stripped ReDecompile 0x1012f4 | grep -E 'strcmp|fwrite|exit|getenv|fopen'
      iVar2 = strcmp(pcVar5,"-q");
        iVar2 = strcmp(pcVar5,"-t");
            fwrite("usage: tally [-q] [-t N] [FILE]\n",1,0x20,stderr);
            exit(2);
      __stream = fopen(pcStack_808,"r");
    pcVar5 = getenv("TALLY_AUDIT");
```

The decompiler's output is a *hypothesis* too (Chapter 6): it says `main` compares each argument with `"-q"` and `"-t"`, treats anything else that starts with `-` as an error (`fwrite` of the usage text to `stderr`, then `exit(2)`), opens a file with `fopen`, and calls `getenv` once (the sort is in the part of `main` that these lines leave out). That is what the strings suggested, now tied to code.

**What you can predict.** Write the predictions before you run anything: *with no arguments `tally` reads standard input; `-t 1` limits the output to one line; `-q` removes the header; an unknown option prints the usage text to standard error and exits with status 2; with `TALLY_AUDIT` set, one more line appears on standard error.* Each of these is a sentence that running the program can make false. That is what makes it a prediction.

## 8.4 Imports as capabilities

The import list is the most compact statement of what a program *can* do, and it is worth reading for the programs you meet as well as the ones you study. The same script on the case study's stripped curl:

<!-- run: python3 -I imports.py out/curl-stripped network processes environment -->
```console
$ python3 -I imports.py out/curl-stripped network processes environment
out/curl-stripped: 106 imported functions
  network      bind connect getaddrinfo getpeername getsockname getsockopt poll recv select send
               setsockopt socket
  processes    sigaction signal
  environment  getenv geteuid getpwuid ioctl isatty tcgetattr
```

curl imports `socket`, `connect`, `getaddrinfo` and `poll`: it can talk to a network. It does **not** import any function of the *processes* group other than signal handling: no `fork`, no `execve`, no `system`. (A tool that fetches a page has no reason to start another program, and the absence is evidence of that.) It imports `getpwuid` and `isatty`: it looks up the user's home directory and asks whether it is writing to a terminal.

<!-- expect: python3 -I imports.py out/curl-stripped | head -1 => 106 imported functions -->
<!-- expect: ./gh.sh run curl-stripped ReCallGraph 0x122550 1 | tail -n +2 | wc -l => 42 -->
The program imports 106 functions in all, and **only from the C library**:

<!-- run: readelf -d out/curl-stripped | grep NEEDED -->
```console
$ readelf -d out/curl-stripped | grep NEEDED
 0x0000000000000001 (NEEDED)             Shared library: [libc.so.6]
```

curl is a network program, yet the network library is not a dependency: the case study is built with libcurl *linked into the executable* (the case study's README says why), so the code that implements HTTP is inside the file and the dynamic imports are only the system interface. That is finding H5 in §8.9, and it is the kind of fact that is important to know before you search for a `libcurl.so` that does not exist.

Imports are **not** a complete list of capabilities:

- A **statically linked** program has no import table. The same question is then asked of its strings and of the system calls it can make (§8.9, and Chapter 14).
- A program can load a library at run time with `dlopen` and ask for functions by name with `dlsym`: the functions it then uses are not in the table, but `dlopen` and `dlsym` are.
- A program can make a **system call directly** with the `syscall` instruction, without any import ([Book 1, Chapter 2](../../../book_001/chapters/02-first-executable/README.md) does it throughout). The import table does not show those.
- The *absence* of an import is weaker than its presence: it tells you what the program cannot do the easy way.

## 8.5 Strings to functions: the case study

Back to the scale of real software. The stripped curl has 1,263 functions in Ghidra's database once we add `main`, and none has a name. Where to start? **From what it says.** The first feature in the case study's plan that we will investigate is the one that prints the program's version (feature 8 in [the case-study plan](../../case-study/README.md)):

<!-- run: strings -a out/curl-stripped | grep -nE '^(Release-Date|Protocols|Features):' -->
```console
$ strings -a out/curl-stripped | grep -nE '^(Release-Date|Protocols|Features):'
4712:Release-Date: %s
4714:Protocols:
4716:Features:
```

Three strings, one for each line of `curl --version`'s output after the first. A string tells you what a program says; the **cross-references** to it tell you *who says it*. `ReFuncForString` finds, for each string that contains some text, the function that refers to it:

<!-- run: ./gh.sh run curl-stripped ReFuncForString Release-Date -->
```console
$ ./gh.sh run curl-stripped ReFuncForString Release-Date
0011e5b0 656 FUN_0011e5b0
```

<!-- run: ./gh.sh run curl-stripped ReFuncForString Protocols: | sort -u -->
```console
$ ./gh.sh run curl-stripped ReFuncForString Protocols: | sort -u
0011e5b0 656 FUN_0011e5b0
```

One function, at `0x11e5b0`, 656 bytes, refers to all three. We have never seen it; we know its job. That is the whole technique of this section, and it is worth saying slowly: **the strings are the labels, the code is what is labelled.** Hypothesis H2 in the findings file in §8.9 is exactly this sentence. A few things make the technique work and fail:

- It works when the program contains *human* text (messages, formats, names), and the more specific the text, the better the label. `"Release-Date:"` names one function; `"%s"` names thousands.
- It fails when the string is **built at run time** (concatenated, decoded, computed) because then there is no whole string in the file; Chapter 1's `hello-vault` and the independent challenge of this chapter's sibling exercises show the encoded kind.
- A string can be used from a **table** (an array of pointers) and not directly from code: then the cross-reference leads to the table, and one more step, to the code that uses the table.

## 8.6 Finding `main` and the first level of the call graph

`main` is not found by Ghidra in curl either; `findmain.py` finds it:

<!-- run: python3 -I ../04-reading-disassembly/findmain.py out/curl-stripped -->
```console
$ python3 -I ../04-reading-disassembly/findmain.py out/curl-stripped
entry point 0xdeb0; main is at 0xdda0
```

<!-- run: ./gh.sh run curl-stripped ReDefineFunction 0x10dda0 main -->
```console
$ ./gh.sh run curl-stripped ReDefineFunction 0x10dda0 main
0010dda0 244 main
```

<!-- run: ./gh.sh run curl-stripped ReCallGraph 0x10dda0 1 -->
```console
$ ./gh.sh run curl-stripped ReCallGraph 0x10dda0 1
0010dda0 244 main
  0010d800 10 fcntl [import]
  0010da70 10 signal [import]
  0010dc50 10 open [import]
  00113e30 196 FUN_00113e30
  00113f00 243 FUN_00113f00
  0011f7e0 226 FUN_0011f7e0
  00122550 2357 FUN_00122550
  001273d0 19 FUN_001273d0
```

`main` is 244 bytes. It calls three library functions, `fcntl`, `signal` and `open`, and five functions of its own. The library calls are a first hint of what `main` does by itself: `fcntl` and `open` together look like "check that a descriptor is valid and open something if it is not", and `signal` like "set up how a signal is handled" (the answer key will say in §8.10 that `main` makes sure descriptors 0 to 2 are open, opening `/dev/null` for any that is not, and ignores `SIGPIPE`). Of the five functions of its own, one is not like the others:

```text
   main  (244 bytes)
     |
     +-- FUN_00113e30   196 bytes   called first
     +-- FUN_00113f00   243 bytes   called last-ish
     +-- FUN_0011f7e0   226 bytes   also called from the parser we will meet in §8.7
     +-- FUN_00122550  2357 bytes   <-- by far the biggest: 42 distinct callees of its own
     +-- FUN_001273d0    19 bytes   tiny
```

Size is a clue. In a program written as `main` + one function that does the work, `main` is small and delegates: the 2,357-byte function is the work, and the three small ones around it are set-up and tear-down (we will see in §8.10 that the answer key agrees). Two things the biggest function calls are in this chapter's findings already: the version printer (§8.5) and, as we are about to see, the command-line parser.

The call graph has a blind spot, and it is the subject of §8.7: it contains only the calls that are *written as calls*.

## 8.7 The functions a call graph cannot reach

Return to `tally`. `main` calls `qsort`, and `qsort` must call a function that compares two elements. Where is that function? Not in the call graph of §8.3, because `main` never calls it: it passes its **address** to `qsort`, which calls it. A function reached only through a pointer has no call instruction aimed at it, so automatic analysis can easily miss it, and so does a call graph. (Ghidra misses `main` itself in the programs of this chapter for the same kind of reason: `_start` passes `main`'s address to `__libc_start_main`, it does not call it.)

But the address had to be loaded into a register to be passed, and **that** is visible. The fourth argument of `qsort` goes in `rcx` ([Appendix C](../../../book_001/appendices/C-registers-flags-abi.md)), so the instruction that loads `rcx` just before `call qsort` names the function:

<!-- run: python3 -I callback_arg.py out/tally-stripped qsort rcx -->
```console
$ python3 -I callback_arg.py out/tally-stripped qsort rcx
call to qsort at 0x14dd: rcx was set at 0x14d1 to the address 0x12e9
```

Address `0x12e9` in the file, `0x1012e9` in Ghidra. Eleven bytes: a very small function. We tell Ghidra it is a function, and read what it is:

<!-- run: ./gh.sh run tally-stripped ReDefineFunction 0x1012e9 by_score -->
```console
$ ./gh.sh run tally-stripped ReDefineFunction 0x1012e9 by_score
001012e9 11 by_score
```

<!-- run: ./gh.sh run tally-stripped ReDecompile 0x1012e9 -->
```console
$ ./gh.sh run tally-stripped ReDecompile 0x1012e9
int by_score(long param_1,long param_2)

{
  return *(int *)(param_2 + 0x18) - *(int *)(param_1 + 0x18);
}
```

It subtracts the integer at offset `0x18` of its second argument from the one at offset `0x18` of its first. A comparison function returns negative, zero or positive; this one returns `second - first`, so the element with the *larger* number sorts *first*: the list is in **descending** order. And the **record** has a number at offset 0x18 (24), so the 24 bytes before it are something else, almost certainly the name of at most 23 characters plus its terminator (the `%23s` of §8.2). The third argument of `qsort` is the size of an element: the disassembly in the call showed `mov edx, 0x1c`, 28 bytes: 24 for the name and 4 for the number. A *data structure* has been recovered from the shape of three function calls.

Now we can check the predictions of §8.3 by running the program, as the first step of Chapter 9:

<!-- run: out/tally-stripped samples/scores.txt -->
```console
$ out/tally-stripped samples/scores.txt
best 3 of 6 scores:
1. margaret 99
2. grace 97
3. ada 91
```

<!-- run: out/tally-stripped -q -t 1 samples/scores.txt -->
```console
$ out/tally-stripped -q -t 1 samples/scores.txt
1. margaret 99
```

<!-- run[2]: out/tally-stripped -z -->
```console
$ out/tally-stripped -z
usage: tally [-q] [-t N] [FILE]
```

<!-- run: TALLY_AUDIT=1 out/tally-stripped -q -t 1 samples/scores.txt 2>&1 >/dev/null -->
```console
$ TALLY_AUDIT=1 out/tally-stripped -q -t 1 samples/scores.txt 2>&1 >/dev/null
audit: read 6, skipped 1
```

Four predictions, four confirmations. The decompiler also told us that the *default* number of lines is three (the variable it initialized to `3`), which the first run shows. The source, the answer key, is short:

<!-- listing: samples/tally.c:22-52 -->
```c
    int top = 3, quiet = 0, i;
    const char *path = NULL;
    for (i = 1; i < argc; i++) {
        if (strcmp(argv[i], "-q") == 0) quiet = 1;
        else if (strcmp(argv[i], "-t") == 0 && i + 1 < argc) top = atoi(argv[++i]);
        else if (argv[i][0] == '-') usage();
        else path = argv[i];
    }
    FILE *in = path ? fopen(path, "r") : stdin;
    if (!in) { perror("tally"); return 1; }

    struct entry list[64];
    int n = 0, skipped = 0;
    char line[128];
    while (fgets(line, sizeof line, in) && n < 64) {
        char name[24];
        int score;
        if (sscanf(line, "%23s %d", name, &score) == 2) {
            strcpy(list[n].name, name);
            list[n].score = score;
            n++;
        } else {
            skipped++;
        }
    }
    qsort(list, n, sizeof list[0], by_score);
    if (!quiet) printf("best %d of %d scores:\n", top, n);
    for (i = 0; i < n && i < top; i++) printf("%d. %s %d\n", i + 1, list[i].name, list[i].score);
    if (getenv("TALLY_AUDIT")) fprintf(stderr, "audit: read %d, skipped %d\n", n, skipped);
    return 0;
}
```

Two details the binary hides are worth noticing against it. `usage()` is a function in the source, but it has **no function of its own in the binary**: the compiler inlined it (it was called from two places, and it is two lines). And `atoi` became `strtol`: the compiler (or the C library's headers) chose a different function from the one the programmer wrote. A static analyst reads what the *compiler* produced, and the habit is to ask "what could the source have been?" rather than "what was the source?".

## 8.8 The case study, feature 1: the command-line parser

Now the same method at the scale of curl, for the first feature in the case-study plan: *how does curl parse its command line?* Start, as always, from what it says. A program that parses options must complain about bad ones:

<!-- run: strings -a out/curl-stripped | grep -nE 'is unknown|is badly used|try .curl --help' -->
```console
$ strings -a out/curl-stripped | grep -nE 'is unknown|is badly used|try .curl --help'
4755:is unknown
4757:is badly used here
6303:curl: try 'curl --help' for more information
```

Find who refers to them. Two functions are in a position to say them:

<!-- run: ./gh.sh run curl-stripped ReFuncForString "is unknown" -->
```console
$ ./gh.sh run curl-stripped ReFuncForString "is unknown"
0011e910 172 FUN_0011e910
```

<!-- run: ./gh.sh run curl-stripped ReFuncForString "try 'curl" -->
```console
$ ./gh.sh run curl-stripped ReFuncForString "try 'curl"
0011f6c0 284 FUN_0011f6c0
```

`0x11e910` (172 bytes) holds the *"is unknown"* and *"is badly used here"* messages: a function that turns an error into words. `0x11f6c0` (284 bytes) holds the *"try 'curl --help'"* line: a function that prints a complaint and points the user to help. Who calls the first of these?

<!-- run: ./gh.sh run curl-stripped ReCallers 0x11e910 -->
```console
$ ./gh.sh run curl-stripped ReCallers 0x11e910
0011de40 585 FUN_0011de40   call at 0011df3f
0011de40 585 FUN_0011de40   call at 0011e069
00124850 1806 FUN_00124850   call at 00124b1f
```

Two callers, one of which, `0x11de40`, calls it from two places. That is our candidate for the parser: it also calls the second message printer (the graph below) and the 18,785-byte function at `0x119410`, which is the **largest function in the whole program**:

<!-- run: ./gh.sh run curl-stripped ReCallGraph 0x11de40 1 -->
```console
$ ./gh.sh run curl-stripped ReCallGraph 0x11de40 1
0011de40 585 FUN_0011de40
  0010d890 10 __stack_chk_fail [import]
  00113d30 145 FUN_00113d30
  00119410 18785 FUN_00119410
  0011e910 172 FUN_0011e910
  0011f6c0 284 FUN_0011f6c0
  0011f7e0 226 FUN_0011f7e0
```

<!-- run: ./gh.sh run curl-stripped ReListFunctions | sort -k2 -n -r | head -3 -->
```console
$ ./gh.sh run curl-stripped ReListFunctions | sort -k2 -n -r | head -3
00119410 18785 FUN_00119410
0010e1c0 11240 FUN_0010e1c0
00176470  6795 FUN_00176470
```

```text
   main ---> FUN_00122550 ---> FUN_0011de40 ---> FUN_00119410   (18,785 bytes: the biggest function in the program)
                         \                   \--> FUN_0011e910   "is unknown", "is badly used here"
                          \                   \-> FUN_0011f6c0   "try 'curl --help' for more information"
                           \--> FUN_0011e5b0                      "Release-Date:", "Protocols:", "Features:"
```

Hypothesis H3: `0x11de40` is a **parser** whose per-option work is done by the huge `0x119410`. Why would a function be 18 KB? A program that accepts hundreds of options has a hundred small decisions to make, and the compiler turns "one case per option" into one very large function. The size is the evidence of the *shape* of the code, and we can hold that as medium confidence until a dynamic test (Chapter 9) shows `0x119410` receiving the options one at a time.

## 8.9 Writing the findings down

An investigation that lives in your head is lost the moment you sleep. The deliverable of static analysis is a **findings file**: each hypothesis with its evidence, its confidence, and how it will be tested. The file for this chapter's curl work is a handful of lines, and it is a listing from the repository, so what you read is what the test checked:

<!-- listing: findings-curl.md -->
```console
# Static findings: the case study's stripped curl (Ghidra addresses; subtract 0x100000 for file addresses)

H1  0x10dda0 is main (244 bytes).
    Evidence: the instruction before the call to __libc_start_main in _start loads this address (findmain.py).
    Confidence: high.   Test in Chapter 9: a breakpoint here is hit once, with argc in edi.

H2  0x11e5b0 prints the --version text (656 bytes).
    Evidence: the only function that refers to the strings "Release-Date:", "Protocols:" and "Features:"; it is called from 0x122550.
    Confidence: high.   Test in Chapter 9: it runs for --version and for nothing else.

H3  0x11de40 is the command-line parser (585 bytes); it calls the 18,785-byte function at 0x119410 for each option.
    Evidence: it calls the function that builds the "is unknown" / "is badly used here" messages (0x11e910) and the one that
    prints "try 'curl --help'" (0x11f6c0); 0x119410 is the largest function in the program.
    Confidence: medium for the parser, low for what 0x119410 does inside.   Test in Chapter 9: arguments seen at 0x119410.

H4  0x122550 is the function that does the work for a whole run (2,357 bytes, 42 distinct direct callees).
    Evidence: the largest direct callee of main; it calls the parser (H3) and the version printer (H2).
    Confidence: medium.   Test: it runs once per curl process.

H5  The program is dynamically linked against the C library only; libcurl is inside it.
    Evidence: 106 imported functions, all from the C library (imports.py), among them socket, connect, getaddrinfo and poll.
    Confidence: high.
```

Three habits are in that file. **Each claim has an identifier**, so a later note can refer to it ("H3 is now confirmed"). **Evidence is separate from the claim**, so a reader can disagree with the inference without disputing the observation. And **confidence has a reason**: "medium for the parser, low for what `0x119410` does inside" says exactly where the next effort should go. [Chapter 1's log template](../01-what-is-reverse-engineering/investigation-log-template.md) is the longer form.

## 8.10 Checking against the answer key

Only now do we open the answer key. The case study built the same code with symbols, so `nm` knows what every address is called; `keymap.py` looks an address up (it accepts Ghidra's addresses and file addresses and says which it assumed):

<!-- run: python3 -I keymap.py 0x10dda0 0x11e5b0 0x11de40 0x119410 0x11e910 0x11f6c0 0x122550 -->
```console
$ python3 -I keymap.py 0x10dda0 0x11e5b0 0x11de40 0x119410 0x11e910 0x11f6c0 0x122550
0x10dda0: main (nm: 0xdda0, 260 bytes) (a Ghidra address: 0x100000 subtracted)
0x11e5b0: tool_version_info (nm: 0x1e5b0, 678 bytes) (a Ghidra address: 0x100000 subtracted)
0x11de40: parse_args (nm: 0x1de40, 622 bytes) (a Ghidra address: 0x100000 subtracted)
0x119410: getparameter (nm: 0x19410, 18988 bytes) (a Ghidra address: 0x100000 subtracted)
0x11e910: param2text (nm: 0x1e910, 312 bytes) (a Ghidra address: 0x100000 subtracted)
0x11f6c0: helpf (nm: 0x1f6c0, 284 bytes) (a Ghidra address: 0x100000 subtracted)
0x122550: operate (nm: 0x22550, 2453 bytes) (a Ghidra address: 0x100000 subtracted)
```

<!-- expect: python3 -I keymap.py 0x10dda0 => main -->
<!-- expect: python3 -I keymap.py 0x11e5b0 => tool_version_info -->
<!-- expect: python3 -I keymap.py 0x11de40 => parse_args -->
H1 is right: `0x10dda0` is `main`. H2 is right: `0x11e5b0` is `tool_version_info`. H3 is right about the parser, `parse_args`, and about its helpers: `getparameter` is the 18,988-byte function that handles one option (our guess of "the huge one does the per-option work" was correct, and the key's `getparameter` is the name we would have chosen), `param2text` turns an error into text and `helpf` prints the "try `curl --help`" complaint. H4 was only *medium* and deserves a second look: `0x122550` is `operate`, "run the whole operation", the right idea, though "the function that does the work for a whole run" was a little too proud (a good part of the work is in what *it* calls: that is feature 5, which Chapter 9 meets). And the three small functions around the big one in the call graph of `main` were set-up and tear-down, as predicted:

<!-- run: python3 -I keymap.py 0x113e30 0x113f00 0x11f7e0 0x1273d0 -->
```console
$ python3 -I keymap.py 0x113e30 0x113f00 0x11f7e0 0x1273d0
0x113e30: globalconf_init (nm: 0x13e30, 202 bytes) (a Ghidra address: 0x100000 subtracted)
0x113f00: globalconf_free (nm: 0x13f00, 243 bytes) (a Ghidra address: 0x100000 subtracted)
0x11f7e0: errorf (nm: 0x1f7e0, 232 bytes) (a Ghidra address: 0x100000 subtracted)
0x1273d0: tool_init_stderr (nm: 0x273d0, 19 bytes) (a Ghidra address: 0x100000 subtracted)
```

`globalconf_init`, `globalconf_free`, `errorf`, `tool_init_stderr`: initialize and release the global configuration, report an error, set up the error stream. And the three library calls that `main` makes itself are in the source, a few lines apart:

<!-- run: grep -nE 'fcntl\(STDIN_FILENO|signal\(SIGPIPE' ../../case-study/src/curl-8.23.0/src/tool_main.c -->
```console
$ grep -nE 'fcntl\(STDIN_FILENO|signal\(SIGPIPE' ../../case-study/src/curl-8.23.0/src/tool_main.c
91:  while((fcntl(STDIN_FILENO, F_GETFD) == -1)) {
187:  (void)signal(SIGPIPE, SIG_IGN);
```

`fcntl(STDIN_FILENO, F_GETFD)` is the test "is descriptor 0 open?" (with `open` of `/dev/null` as the repair) and `signal(SIGPIPE, SIG_IGN)` is the ignored signal: both guesses were right, and both were made from three import names. The method had **no names** and recovered almost all of this by reading strings, sizes and the call graph. Where it was less sure (H4), the evidence said so. Checking against the key is not cheating after the fact; it is how an analyst learns which kinds of evidence were reliable on *this* kind of program.

## 8.11 The limits of static analysis

- **Pointers hide code.** Anything called through a function pointer (qsort's comparison, a callback installed in a library, a table of handlers, a C++ virtual call) is invisible to a call graph. §8.7's trick finds the common cases (an address passed to a call, an address stored in a table), and Chapter 11 returns to it.
- **The data decides.** A static view shows every branch and not which one is taken. "Which option does the user type?" is a question about a *run*.
- **Names lie, or are absent.** On a stripped program every name you have is one you chose. Chapter 9's breakpoints and Chapter 14's system calls give independent checks.
- **Packing and obfuscation.** A packed program shows the unpacker, not the program ([Chapter 3](../03-identifying-an-executable/README.md)); an encoded string shows no text (Chapter 1's `hello-vault`).
- **Everything is a hypothesis.** The decompiler, the call graph and your own notes are interpretations. A finding is *confirmed* only when an experiment agrees.

## 8.12 Guided exercises

Every exercise has a written solution in [`exercises/solutions/ch08/`](../../exercises/solutions/ch08/) and a checker, `check_ch08.py`. Try them first.

1. **The hidden control.** In `out/tally-stripped`, which environment variable does the program read, how did you find it without running the program, and what does it change?
2. **Predict, then run.** Using only static evidence, write down the exact output of `out/tally-stripped -t 2 samples/scores.txt` (the file has a comment line in it). Then run it.
3. **A feature of curl.** Starting from the string `Protocols:`, find the function that prints it. What is its address in the file (not Ghidra's), and what is it called in the answer key?
4. **Main's callees.** Which five functions does curl's `main` call directly? Name them with the answer key and say what each is for.
5. **The biggest functions.** What are the three largest functions in the stripped curl, by size? Which one did we meet in this chapter, and what is it?
6. **Capabilities.** From the import list alone: can curl start another program? Read a user's password file entry? Open a socket? Say which imports are the evidence for each.

## 8.13 Independent challenge

`out/relay-stripped` is a small command relay (`relay ready (ping, echo TEXT, quit)`). It has **one more command** than the usage line mentions, and it is only available in a certain mode. Without running the program, find the extra command, the mode, and the exact line it prints. Write your findings as a findings file (§8.9). Then run the program to test your predictions.

## 8.14 Documentation exercise

`nm` is the tool behind `imports.py`. In `man nm`, find what the letters `U`, `T`, `t` and `w` mean, and what `-D` does. Predict what `nm out/tally-stripped` and `nm -D out/tally-stripped` print, and then check.

## 8.15 Summary

- Static analysis answers five questions in order: *what is it, what does it need, what does it say, where does it start, what does each part do*. Each answer narrows the next.
- **Imports** are a short list of what a program can do; **strings** are labels; **cross-references** join the two to code; **sizes** hint at the shape of code.
- A call graph holds only the calls written as calls. Functions reached through pointers are found by looking at what is *passed* (a register loaded just before a library call).
- Ghidra's addresses for a position-independent program are 0x100000 above the file's: always know which kind of address you are holding.
- A **findings file** with evidence and confidence is the product of static analysis. Chapter 9 tests it by running the program.

## 8.16 What to carry forward

- The case study's addresses (Ghidra's): `main` `0x10dda0`, `operate` `0x122550`, `parse_args` `0x11de40`, `getparameter` `0x119410`, `tool_version_info` `0x11e5b0`. Subtract `0x100000` for file addresses, which are what GDB sees *after adding its own base* (Chapter 9 §9.2).
- The scripts: `ReCallGraph`, `ReCallers`, `ReDefineFunction`, `ReFuncForString`; `imports.py`, `keymap.py`, `callback_arg.py`.
- The two unfinished features: **feature 5**, the callbacks that receive the downloaded data, hide behind function pointers (§8.7), and **feature 8**'s output is only *predicted* here. Both are tested in Chapter 9.
