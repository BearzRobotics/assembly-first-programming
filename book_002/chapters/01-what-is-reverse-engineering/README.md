# Chapter 1 — What Is Reverse Engineering?

<!-- diagrams: 4 -->

**Prerequisites:** [Book 1](../../../README.md), mainly Chapter 2 (assemble, link, run), Chapter 9 (functions and the stack), Chapter 22 (debugging as an experiment) and Chapter 25 (calling C library functions). You need a Linux shell (Book 1's [Appendix A](../../../book_001/appendices/A-linux-wsl-setup.md) sets one up, under WSL or a virtual machine) and `gcc`, `gdb`, `ltrace`, `strace` and the binutils. Ghidra comes in Chapter 2; this chapter uses only the tools you already have.

**By the end of this chapter you can:**
- Say what reverse engineering is, what it is for, and how it differs from debugging and from vulnerability research.
- Explain static and dynamic analysis, and say which questions each can answer.
- State the legal and ethical limits you work within, in the terms the primary sources use (and know that this book is not legal advice).
- Run the **investigation loop**: observe, hypothesize, predict, test, document.
- Carry out a complete small investigation of an unknown executable with `file`, `strings`, `ltrace`, `strace`, `objdump` and `gdb`, and write it down.

## 1.1 What reverse engineering means

Book 1 taught you to *write* programs: you decided what the program should do, and the computer did it. This book is the other direction. Someone else already made the program, and all you have is the **executable**: a file of machine code and data. **Reverse engineering** is the work of discovering what such a program does, how it is built, and why, starting from that file and from what it does when it runs, without the source code.

The name comes from engineering: forward engineering goes from design to product, reverse engineering goes from product to design. Nothing in the definition says "break into". A mechanic who takes a gearbox apart to learn what is inside it is reverse engineering. So is a person who reads a file format by looking at the bytes of a few files. What the word *does* promise is a particular posture: you do not get to read the author's explanation, so every statement you make about the program is an **inference** from evidence, and it should be one you can defend.

That is why this book spends so much time on method. Tools change every few years. The habit of saying "here is my claim, here is the evidence, here is what would prove me wrong" does not.

## 1.2 Why it is useful

People reverse engineer programs for reasons that have nothing to do with attacking anyone:

- **Interoperability.** A program must talk to another one (or read its files), and the documentation does not exist or is wrong. You find out what the format or protocol really is.
- **Security assessment of software you run.** Is that vendor's utility doing only what its manual says? What does it send over the network?
- **Recovering knowledge that was lost.** The source code is gone, the author has left, the machine that built it no longer exists, and the program must still be maintained.
- **Compatibility and preservation.** Old software must keep running on new systems.
- **Malware analysis and incident response.** Defenders need to know what a hostile program does so they can detect and remove it. (This book analyzes only programs it writes itself. See §1.6.)
- **Learning.** Reading what a compiler produced is the best way to understand compilers, calling conventions and data layouts, which Book 1 only began to show.

Every one of those is a *question about a specific program*, and the first job in each is the same: turn the question into something you can test.

## 1.3 Static and dynamic analysis

There are two ways to learn about a program, and a reverse engineer uses both all the time.

**Static analysis** studies the program **without running it**: the file's headers, its strings, its disassembly, its structure. It is safe (nothing executes), complete in principle (it can see code that never runs on your inputs) and slow (you must work out what the code would do by reading it).

**Dynamic analysis** studies the program **while it runs**: its system calls, its library calls, its memory, what it prints, how it responds to different inputs. It is fast and concrete (you see what *did* happen) and incomplete (you see only the paths your inputs took), and it requires you to run something you do not fully understand, which is why §1.6 and Chapter 2 care about safe environments.

```text
          STATIC                                        DYNAMIC
   the file on disk, at rest                      the process, running

   +-----------------------------+              +-------------------------------+
   | headers, sections, strings, |              | system calls   (strace)       |
   | symbols, disassembly,       |              | library calls  (ltrace)       |
   | decompiled pseudocode       |              | memory and registers (gdb)    |
   +-----------------------------+              | input -> output behaviour     |
     sees ALL the code                          +-------------------------------+
     proves nothing about one run                 sees ONE path through the code
     safe: nothing executes                       needs a place where running is safe

   Good investigations alternate: a static finding becomes a prediction,
   a dynamic run confirms or kills it, and the result points at the next thing to read.
```

Neither is better. A string you find statically tells you the program *contains* a message, not that it ever prints it. A trace you capture dynamically shows the program *did* call a function, not what else it could have called. §1.8 uses both on one small program.

## 1.4 Reverse engineering and debugging

The tools overlap (you will use `gdb` here), but the questions differ.

| | Debugging (Book 1, Chapter 22) | Reverse engineering |
|---|---|---|
| Source code | you have it (or wrote it) | you do not |
| The question | *why does this program not do what I intended?* | *what does this program do, and how?* |
| What counts as a bug | a difference between the program and your intention | there is no intention to compare with: only behaviour |
| The ending | the fix | a **description** you can defend (and sometimes a re-implementation) |
| Typical first tool | the failing test and the source | `file`, then `strings`, then what the program does |

A debugger answers "what is in this register right now?". Reverse engineering uses that answer as one piece of evidence toward "what is this function for?".

## 1.5 Reverse engineering and vulnerability research

**Vulnerability research** is reverse engineering (or source review) with one question: *can this program be made to do something its author did not intend, in a way that matters for security?* It is a specialty with its own techniques (fuzzing, exploit development, memory-safety analysis), and it deserves its own books. This book teaches the part underneath all of it: *understanding what a program does and how it is laid out*. Vulnerability research needs that understanding; most reverse engineering does not need exploitation at all. The projects in this book are about understanding, interoperability and documentation.

## 1.6 Ethical and legal considerations

**This is not legal advice**, and the law differs between countries, between contracts and between years. What I can do honestly is show you where the primary sources live, quote what they say, and give you a few habits that keep you out of trouble.

Two sources, because they say different things and both are widely cited. I read both texts while writing this section.

- **The European Union**, Directive 2009/24/EC on the legal protection of computer programs, [Article 6 ("Decompilation")](https://eur-lex.europa.eu/eli/dir/2009/24/oj). It says the rightholder's authorisation is not required where reproduction of the code and translation of its form are "indispensable to obtain the information necessary to achieve the interoperability of an independently created computer program with other programs", provided conditions are met: the acts are performed by a person with a right to use a copy of the program; the information has not previously been readily available; and the acts are confined to the parts of the program necessary for interoperability. Paragraph 2 then limits what you may do with what you learn: not for other goals, not given to others except as interoperability requires, and not to develop "a computer program substantially similar in its expression".
- **The United States**, [17 U.S.C. §1201(f) ("Reverse Engineering")](https://www.law.cornell.edu/uscode/text/17/1201). It lets a person who has lawfully obtained the right to use a copy of a computer program circumvent an access control "for the sole purpose of identifying and analyzing those elements of the program that are necessary to achieve interoperability of an independently created computer program with other programs", where those elements have not previously been readily available, and subject to further conditions in the same section.

Notice the shape they share: a **lawful copy**, a **specific purpose** (interoperability), **only the parts needed**, and **limits on use** of what you learn. Notice also what they do not say: nothing there blesses reverse engineering for any purpose at all, and neither text overrides a contract (a licence that forbids it may still apply), a trade-secret law, or the law of your own country.

Habits that follow from this, and that the rest of the book assumes:

1. **Analyze only what you have the right to analyze.** Your own programs, software that is open source or that you have a licence to study, samples provided for the purpose. This book's samples are all written by its author, with the source in the repository.
2. **Write down the purpose before you start**, in the first line of the investigation log (§1.7). A purpose written in advance keeps a project honest.
3. **Keep what you learn separate from what you may copy.** Chapters 27 to 31 return to this as *clean-room* practice: one person describes behaviour, another writes the implementation.
4. **Do not run unknown code where it can hurt you.** Chapter 2 builds the environment. Until then, run only the samples that this book builds from its own source.
5. **Report, do not exploit.** If you find a security problem in someone else's software, tell its maintainers. Many projects publish a security contact and a disclosure policy.

## 1.7 The investigation loop

Book 1's Chapter 22 described debugging as an experiment. Reverse engineering is the same experiment with a harder first step, because you have no intended behaviour to compare with and so must **write your own questions**. The loop has five parts:

```text
                  +--------------------------------------------+
                  |                                            |
                  v                                            |
           1. OBSERVE  ---->  2. HYPOTHESIZE  ---->  3. PREDICT
        (look; copy what      (one specific claim    (if it is true, something
         you see, exactly)     that could be false)   else MUST also be true)
                                                         |
                                                         v
           5. DOCUMENT  <----------------------------  4. TEST
        (the claim, the evidence,                     (run the command that
         what you did NOT test)                        can prove it wrong)
                  |
                  +----> a CONFIRMED claim becomes a finding;
                         a REJECTED one is crossed out, which is progress;
                         either one tells you what to observe next
```

- **Observe** means *copying down what you see, not what you think it means*. "`strings` printed the line `open-sesame`" is an observation. "The password is `open-sesame`" is a hypothesis.
- A good hypothesis is **specific and falsifiable**: "the string `open-sesame` is passed to a comparison function" can be killed by one trace.
- The **prediction** is what makes it testable: *if* the string is compared, *then* a call that receives it will show up in `ltrace`.
- **Document** as you go, in a log, because by the end of an hour you will not remember which of your beliefs came from evidence. The template used in this book is below (and it is a file in this chapter's directory, so it is tested like everything else):

<!-- listing: investigation-log-template.md:1-20 -->
```text
# Investigation log: <sample name>

Sample:        <file name>   sha256: <hash>   size: <bytes>
Question:      <what am I trying to find out? one sentence>
Environment:   <OS, tool versions, whether the sample was run, in what kind of VM>

## Entries (one per experiment; newest last)

### 1. <what I looked at, with the exact command>
Observation:   <what I saw, copied, not summarized>
Hypothesis:    <a specific statement that could be false>
Prediction:    <if it is true, then this other thing must also be true>
Test:          <the exact command that checks the prediction>
Result:        CONFIRMED | REJECTED | UNCLEAR     <the output that decided it>

## Findings (only what the entries support)
- <finding> (entries 1, 3)

## Open questions and what I did not test
- <...>
```

The last section is not decoration. A reverse engineer's most important sentence is "I did not test this".

## 1.8 A first investigation: `hello-secret`

Build the two samples of this chapter. They are small C programs; you are given the **binaries**, and the source stays hidden until §1.9 (the build command shows where it is, but resist reading it first, or the exercise is wasted). The compiler flags are pinned and chosen to make the simplest binary gcc can produce: no position-independent code, no stack protector, no control-flow markers, no unwind tables. Chapter 6 puts those back, and shows what they look like.

```console
$ make
```

You now have `hello-secret` and `hello-vault`. This section investigates the first. The pinned build is gcc 15.2.0 (Ubuntu 26.04): addresses in this section are those of that build, and the tests of this chapter will tell you if your compiler produces a different one.

**Question (the first line of the log):** *what does `hello-secret` do, and what input makes it behave differently?*

### Step 1: run it, and watch what it does

Nothing here is dangerous, but note the habit: you run an unknown program only because you know where it came from.

<!-- run[2]: ./hello-secret -->
```console
$ ./hello-secret
usage: hello-secret PASSPHRASE
```

It wants one argument, and says what it is called. **Observation:** with no argument it prints a usage line and (the test confirms it) exits with status 2. Try a guess:

<!-- run[1]: ./hello-secret guess -->
```console
$ ./hello-secret guess
The door stays shut.
```

Exit status 1. So the program has at least three outcomes: usage (2), shut (1) and, presumably, something that opens. **Hypothesis A:** *some passphrase makes it print something else and exit 0.* We do not yet know which.

### Step 2: `file`, what kind of thing is this?

<!-- run: file hello-secret | cut -d, -f1-3 -->
```console
$ file hello-secret | cut -d, -f1-3
hello-secret: ELF 64-bit LSB executable, x86-64, version 1 (SYSV)
```

(The full line is longer; it adds the dynamic linker, the build ID and, importantly, the words `dynamically linked` and `not stripped`. Chapter 3 is about reading all of it.) For now: a 64-bit Linux executable for x86-64 that I can run here, which uses shared libraries and still has its symbol names.

### Step 3: `strings`, what text does it contain?

<!-- run: strings -n 6 hello-secret | grep -E 'usage|open|door' -->
```console
$ strings -n 6 hello-secret | grep -E 'usage|open|door'
usage: hello-secret PASSPHRASE
open-sesame
The door opens.
The door stays shut.
```

(I filtered the output; unfiltered, `strings` prints 73 lines on this build, <!-- expect: strings hello-secret | wc -l => 73 -->mostly names of sections and symbols. Reading all of it, once, is part of the exercise.) **Observation:** the usage line, the two door messages, and the word `open-sesame`, which is not a message. **Hypothesis B:** *`open-sesame` is the passphrase.* It is only a hypothesis: the string is in the file, but nothing yet connects it to the comparison.

### Step 4: `ltrace`, what library functions does it call?

`ltrace` runs the program and prints each call it makes into a shared library, with arguments and return value. This is dynamic analysis: it executes the program, so the earlier habit applies.

<!-- run: ltrace ./hello-secret guess 2>&1 | head -2 -->
```console
$ ltrace ./hello-secret guess 2>&1 | head -2
strcmp("guess", "open-sesame")                   = -8
puts("The door stays shut.")                     = 21
```

This is the **prediction of hypothesis B coming true**: if `open-sesame` were compared with the argument, a library call receiving both would appear. It did: `strcmp("guess", "open-sesame")`. The return value is negative because `strcmp` reports the difference of the first bytes that differ (`g` is 8 less than `o`). *That value, -8, is what this machine's C library returns; only its sign is promised by the C standard.* Then `puts` printed the "shut" message and returned 21, the number of bytes written.

<!-- run: ltrace -e strcmp ./hello-secret open-sesame 2>&1 -->
```console
$ ltrace -e strcmp ./hello-secret open-sesame 2>&1
hello-secret->strcmp("open-sesame", "open-sesame") = 0
The door opens.
+++ exited (status 0) +++
```

**Finding 1** (CONFIRMED by a run): the passphrase is `open-sesame`; with it the program prints `The door opens.` and exits 0. Notice that the finding came from *two* tools together: `strings` proposed it and `ltrace` proved it.

### Step 5: `strace`, what does it ask the kernel for?

Where `ltrace` shows calls into libraries, `strace` shows **system calls**, the requests that cross into the kernel (Book 1, Chapter 2). I keep only the `write` calls, and send the program's own output away so the two do not mix:

<!-- run: strace -e trace=write -o trace.tmp ./hello-secret guess > /dev/null; cat trace.tmp -->
```console
$ strace -e trace=write -o trace.tmp ./hello-secret guess > /dev/null; cat trace.tmp
write(1, "The door stays shut.\n", 21)  = 21
+++ exited with 1 +++
```

**Observation:** one `write` to file descriptor 1 (standard output), 21 bytes, which is `puts`'s 20 characters plus the newline. The program does not open any file or use the network: to check that claim, look at what it opens.

<!-- run: strace -e trace=openat ./hello-secret guess 2>&1 | grep -o -E 'ld.so.cache|libc.so.6' -->
```console
$ strace -e trace=openat ./hello-secret guess 2>&1 | grep -o -E 'ld.so.cache|libc.so.6'
ld.so.cache
libc.so.6
```

Only the loader's cache and the C library: the dynamic linker finding `libc` (Chapter 16 shows how). **Finding 2** (CONFIRMED): `hello-secret` reads no files of its own and opens no network connection (it makes no `socket` call: the full trace is one of the exercises).

### Step 6: `objdump`, reading what it is

So far we know *what* happens. To see *how*, read the machine code of `main`. You will learn to do this properly in Chapter 4; here, read it together with the drawing that follows it:

<!-- run: objdump -d -M intel --no-show-raw-insn --disassemble=main hello-secret | sed -n '/<main>:/,/ret/p' -->
```console
$ objdump -d -M intel --no-show-raw-insn --disassemble=main hello-secret | sed -n '/<main>:/,/ret/p'
0000000000401136 <main>:
  401136:	push   rbp
  401137:	mov    rbp,rsp
  40113a:	sub    rsp,0x10
  40113e:	mov    DWORD PTR [rbp-0x4],edi
  401141:	mov    QWORD PTR [rbp-0x10],rsi
  401145:	cmp    DWORD PTR [rbp-0x4],0x2
  401149:	je     40115c <main+0x26>
  40114b:	mov    edi,0x402008
  401150:	call   401030 <puts@plt>
  401155:	mov    eax,0x2
  40115a:	jmp    401198 <main+0x62>
  40115c:	mov    rax,QWORD PTR [rbp-0x10]
  401160:	add    rax,0x8
  401164:	mov    rax,QWORD PTR [rax]
  401167:	mov    esi,0x402027
  40116c:	mov    rdi,rax
  40116f:	call   401040 <strcmp@plt>
  401174:	test   eax,eax
  401176:	jne    401189 <main+0x53>
  401178:	mov    edi,0x402033
  40117d:	call   401030 <puts@plt>
  401182:	mov    eax,0x0
  401187:	jmp    401198 <main+0x62>
  401189:	mov    edi,0x402043
  40118e:	call   401030 <puts@plt>
  401193:	mov    eax,0x1
  401198:	leave
  401199:	ret
```

(The symbol is there because the binary is not stripped: <!-- expect: nm hello-secret | grep ' T main' => 0000000000401136 T main -->`nm` lists `0000000000401136 T main`. Chapter 3 is about what happens when it is.) The structure is short enough to draw:

```text
   main(argc = edi, argv = rsi)
      |
      v
   cmp argc, 2 ------- not equal ----> puts(0x402008 "usage...")   return 2      <- 401145..40115a
      | equal
      v
   rdi = argv[1]       (load argv, add 8, load the pointer)                        <- 40115c..401164
   esi = 0x402027      (a constant address in the file's read-only data)            <- 401167
   call strcmp
      |
   test eax, eax
      |-- eax != 0 ---> puts(0x402043 "The door stays shut.")   return 1            <- 401189..401193
      |
      +-- eax == 0 ---> puts(0x402033 "The door opens.")        return 0            <- 401178..401182
```

Every line of that drawing is a claim about the code, and the earlier tools predicted all of it: the two `puts` results, the three exit statuses (2, 0 and 1), and the `strcmp` with `open-sesame` as its second argument. **The new information is where it is:** `esi` is loaded with the address `0x402027`. Static analysis says that address is where the comparison string lives; the next step confirms it.

### Step 7: `gdb`, ask the running program

Stop the program just before the `call` to `strcmp` (at `0x40116f`, the address in the listing) and look at the two arguments, which on this platform are in `rdi` and `rsi` (the System V calling convention of Book 1, Chapter 25):

<!-- run: gdb -q -batch -ex 'set debuginfod enabled off' -ex 'break *0x40116f' -ex 'run guess' -ex 'x/s $rdi' -ex 'x/s $rsi' hello-secret 2>&1 | grep -E '^0x' | sed -e 's/^0x7ff[0-9a-f]*:/<stack address>:/' -e 's/\t/ /' -->
```console
$ gdb -q -batch -ex 'set debuginfod enabled off' -ex 'break *0x40116f' -ex 'run guess' -ex 'x/s $rdi' -ex 'x/s $rsi' hello-secret
<stack address>: "guess"
0x402027: "open-sesame"
```

(I post-processed the output to remove noise and to replace the stack address, which changes from run to run and machine to machine; the quotes and the address `0x402027` are as printed.) First argument: my guess, on the stack. Second: the string at `0x402027`, exactly the address that the disassembly loaded into `esi`.

**A surprise worth keeping.** My first attempt was the obvious one, `break strcmp`. It stopped, but in the wrong place: the arguments were `"/lib64/ld-linux-x86-64.so.2"` and `"ld-linux-x86-64.so.2"`, not mine. The dynamic loader calls `strcmp` itself while it is starting your program (looking up library names), and a breakpoint *by name* catches the first call from anyone. Breaking on the **address of the call instruction inside `main`** catches only yours. That is the kind of detail that costs an hour if nobody told you, and it is why the log has an "I did not expect this" habit. Chapter 8 returns to breakpoints in depth.

### Step 8: what we know, and what we do not

Here is the log of the investigation, compressed:

| # | Evidence | Claim | Status |
|---|---|---|---|
| 1 | run with 0 and 1 arguments | outcomes: usage (status 2) and shut (status 1) | observed |
| 2 | `strings` | the file contains `open-sesame` | observed |
| 3 | `ltrace` | `strcmp(argument, "open-sesame")` is called | confirmed by a run |
| 4 | `ltrace`, run with `open-sesame` | that argument prints "The door opens." and exits 0 | confirmed by a run |
| 5 | `strace` | one `write` of 21 bytes to fd 1; no files or sockets of its own | confirmed by a run (for these two inputs) |
| 6 | `objdump` and `gdb` | the string at `0x402027` is `strcmp`'s second argument; both messages and all three exit statuses are in `main` | read from the code, confirmed by a run |

**Not tested:** whether any *other* input also opens the door (the code says only an exact match makes `strcmp` return 0, but that is something I read, not something I tried); how the program behaves with arguments longer than the terminal allows; and what it does when output is closed. A claim you have not tested belongs in the last section of the log.

## 1.9 The answer key

Now compare your findings with the source, which is the one luxury real reverse engineering does not give you:

<!-- listing: samples/hello_secret.c:6-18 -->
```c
int main(int argc, char **argv) {
    if (argc != 2) {
        puts("usage: hello-secret PASSPHRASE");
        return 2;
    }
    if (strcmp(argv[1], "open-sesame") == 0) {
        puts("The door opens.");
        return 0;
    }
    puts("The door stays shut.");
    return 1;
}
```

Every claim in the table is in this function, and the disassembly matches it line for line: `argc != 2` is the `cmp ... 0x2`; `strcmp(argv[1], ...)` is the load of `argv[1]` (`add rax,0x8` is `argv + 1`, since pointers are 8 bytes) and the call; the two returns are `mov eax,0x0` and `mov eax,0x1`.

Two lessons, and then you do it yourself.

1. **Static and dynamic findings agreed**, and where they came from different tools the agreement was the evidence. If `ltrace` had shown a different second argument, one of them would have been wrong, and finding out which would have been the next step.
2. **You are never certain.** The source tells you the program's author *intended* this. If the source was all you had, you would still have to run it to know the compiler did what you think. With a binary and no source, the log's "findings" are the best-supported claims, not facts about the author's intent.

## 1.10 Guided exercises

Each exercise has a solution in [`book_002/exercises/solutions/ch01/`](../../exercises/solutions/ch01/), checked by `check_ch01.py`. Try them first.

1. **Two tools, three questions.** Run `file` and `strings` (unfiltered) on `hello-secret`. Write down the three questions that you most want answered next, and for each say which tool of §1.8 could answer it.
2. **Signs, not values.** Run `ltrace ./hello-secret GUESS` for `GUESS` = `open-sesame`, `zzz` and `aaa`. What does `strcmp` return each time? Which part of the return value does the C standard promise, and which part did you just observe is only this library's choice?
3. **Look at `eax`.** In `gdb`, break at the instruction after the call (`0x401174`, the `test`) and print `$eax` for the three guesses of exercise 2 (`p/d $eax`). Which value makes the program take the "opens" branch, and which instruction makes the decision?
4. **System calls.** Use `strace` (without `-e`) on the program. How many `write` calls are there, to which file descriptor, and does the program make any `socket` or `connect` call?
5. **Static only.** Find the passphrase **without running** the program, using only `objdump` or `strings -t x`. Which address in the file holds it, and why does `strings -t x` print a smaller number than the `0x402027` of the disassembly? (Chapter 14 answers the second part fully: for now, find the difference and name it.)
6. **A log.** Write the investigation log of §1.8 in the template of §1.7, with at least four entries, each with a prediction. Then run the commands in your log and check that every "Result" line is true.

## 1.11 Independent challenge

`hello-vault` is the same kind of door, but the passphrase is not stored as text, and `strcmp` is never called. Build it (`make`) and investigate it using only the binary, the tools of this chapter and the manuals. Produce an **investigation log** (template of §1.7) whose findings state: what the program does with its argument; what the passphrase is; and **how you know it**, with the commands. Then run `./hello-vault` with your passphrase to confirm. State, in the last section of the log, one thing you did not test.

A hint at the level of documentation: `ltrace ./hello-vault guess` shows one library call. Which one, and what does that tell you about the first thing the program checks?

## 1.12 Documentation exercise

The GNU `strings` manual ([binutils documentation](https://sourceware.org/binutils/docs/binutils/strings.html), also `man strings` on your machine) says what counts as a string. Find in it: **(a)** the default minimum length, **(b)** the option that makes it print each string's offset, and **(c)** what `-a` and `-d` do. Then test (a) by experiment: make a file that contains the 3-byte string `abc` and the 4-byte string `abcd` (separated by zero bytes), run `strings` on it with and without `-n 3`, and say what you see. Why does this matter for reverse engineering? (Think about what a short string you never see could be.)

## 1.13 Summary

- **Reverse engineering** recovers what a program does and how it is built from the executable and from its behaviour. Every statement you make is an inference; make it one you can defend.
- It is used for interoperability, security assessment of software you run, recovery of lost knowledge, compatibility and preservation, defence, and learning.
- **Static analysis** reads the program at rest (complete, slow, safe); **dynamic analysis** watches it run (concrete, incomplete, needs a safe place to run). Alternate them.
- **Debugging** asks why a program with a known intention misbehaves; reverse engineering has no intention to compare with. **Vulnerability research** asks whether a program can be misused; this book teaches the understanding underneath it.
- The law differs by place. The EU's Directive 2009/24/EC Article 6 and 17 U.S.C. §1201(f) both centre on a lawful copy, interoperability, only the parts needed, and limits on use; neither overrides a contract. Analyze only what you may, write the purpose down first, and do not run unknown code where it can hurt you.
- The **investigation loop**: observe, hypothesize (specific, falsifiable), predict, test, document. The log's last section says what you did **not** test.
- `file`, `strings`, `ltrace`, `strace`, `objdump` and `gdb` gave a defensible description of a 12-line program. A breakpoint by *name* caught the loader's `strcmp` first; a breakpoint on the *call instruction* caught the program's own.

## 1.14 Carry forward

Chapter 2 builds the workbench: Ghidra, GDB set up properly, the supporting tools, and the safe environments in which later chapters run less trustworthy samples. Chapter 3 teaches you to say, from the file alone, what kind of executable you hold. Keep the log template: every chapter after this one asks you to use it.
