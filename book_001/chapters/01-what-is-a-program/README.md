# Chapter 1 — What Is a Program?

**Prerequisites:** You can use a computer and a terminal window. Nothing else. No programming experience is assumed.

**By the end of this chapter you can:**
- Say what a CPU, memory, and an operating system each do, and how they work together.
- Follow a tiny program by hand, instruction by instruction, and predict what it does.
- Describe the path from text you type to a program that runs.
- Explain why this book starts with assembly language, and what you will build with it.
- Find your way around the book: how each chapter is laid out, what the callouts mean, and which chapters come when.

## 1.1 Welcome

Most programming books begin with a language that hides the computer from you. This one does the opposite. We start with the machine itself: its instructions, its memory, and the small number of rules that every program obeys. Then we climb, one carefully chosen step at a time, to loops, functions, data structures, files, and finally to reading a technical manual for a computer you have never seen and working out how to program it.

Why start at the bottom? Because everything else is built from these pieces. A variable in Python, a pointer in C, an object in Java, a function call in Rust: each is a convention for using registers and memory. If you have seen how the machine does it, no language is mysterious. You will know what it costs, what can go wrong, and why. That understanding transfers to every language you will ever use.

You will not write all your future software in assembly. Almost nobody does. We use it as a *teaching* language, because it hides nothing, and then we spend much of the book connecting what you learn to C, Rust, Python, and other languages you may meet.

**Who this is for.** Two kinds of reader:

- **You have never programmed.** Welcome. Nothing is assumed: not variables, not loops, not binary numbers, not what a compiler is. Every term is defined before it is used. Read straight through, and do the exercises.
- **You program in a high-level language but have never looked underneath.** You will recognize ideas quickly; the new part is *seeing* them at machine level. You can skim Chapters 1 and 3, and start working through Chapter 4, but do not skip Chapter 2: that is where your toolbox is set up.

**The method.** Three habits run through the whole book:

1. **Run everything.** Every example is a real program you can build and run, with the output shown. You learn assembly by running it, stepping through it, and breaking it.
2. **Look at it, don't guess.** When something is unclear we open a debugger and *look*: registers, memory, the stack. You will use a debugger (LLDB, with GDB commands alongside) from Chapter 2 on.
3. **Read the manual.** Every time a new instruction, system call, or tool appears, the book tells you where the official documentation is. The last chapters are about reading documentation you have never seen before, so we practice from the start.

## 1.2 A program is a list of instructions

A **program** is a list of very small instructions that a computer carries out one after another. A recipe is a fair comparison: "crack two eggs, whisk, heat the pan." A computer's instructions are far smaller than that. Each one does something tiny:

- copy a number from one place to another;
- add two numbers;
- compare two numbers;
- jump to a different place in the list.

That is more or less the whole vocabulary. Everything you have ever done on a computer (a game, a web page, a video call) was, underneath, a very long list of these tiny steps, carried out billions of times per second.

Two things are worth noticing now, because the rest of the book builds on them.

**The computer does not understand your intent.** A recipe assumes a cook who knows what "until golden" means. A computer does exactly what the instructions say, no more and no less, even when that is plainly not what you meant. Most of programming is saying exactly what you mean. Most of *debugging* is finding where what you said differs from what you meant.

**Instructions and data are both just numbers in memory.** The list of instructions is stored in the computer's memory as numbers. So is the text you type, the picture you view, and the scores in a game. Whether a particular number is an instruction, a letter, or a quantity depends only on how the program *uses* it. You will see this more than once, and it is one of the central ideas of computing.

## 1.3 The three players

Three things cooperate every time a program runs.

**The CPU** (central processing unit) executes instructions. It is extremely fast but has almost no storage of its own: just a handful of tiny slots called **registers**, each holding one number that the CPU is working on right now. You will meet the registers in Chapter 4. (Think of registers as the numbers a person is holding in their head, versus the numbers written in a notebook.)

**Memory** (RAM) is the notebook. Picture an enormously long row of numbered mailboxes. Each mailbox holds one **byte**, a small number from 0 to 255, and the mailbox's number is its **address**. Memory holds the program's instructions and all its data.

**The operating system** (here, Linux) manages the machine and everything attached to it. A program cannot directly touch the screen, the keyboard, a file, or the network. It *asks* the operating system, using a **system call**. The core of the operating system that answers is called the **kernel**. You will make your first system call in Chapter 2.

```text
        +-----------+    addresses     +--------------------------+
        |    CPU    | <--------------> |          Memory          |
        | registers |   read / write   | address 0:     72        |
        +-----------+                  | address 1:    101        |
              |                        | address 2:    108   ...   |
              |                        +--------------------------+
              | system calls
              v
        +--------------------------------+
        |   Operating system (the kernel) | ---> screen, keyboard, files, network
        +--------------------------------+
```

Notice the direction of the arrows. The CPU reads and writes memory directly, whenever it likes. It does *not* reach the screen or the disk directly: for those it goes through the kernel.

### A little closer: what the arrows are

**Wires between the CPU and memory.** The arrows in the picture are real wires, called **buses**. To read a byte, the CPU puts the byte's address on the **address bus** and a "read" signal on a control line, and memory answers on the **data bus** with the value. Writing is the same with the value going the other way. The *width* of the buses and of the registers is what people mean by "64-bit": this CPU's registers hold 64 bits. A 64-bit register could name 2⁶⁴ different mailboxes, far more than any machine has, so real x86-64 processors use only part of the range. On the machine I wrote this on, `grep -m1 'address sizes' /proc/cpuinfo` says `48 bits physical, 48 bits virtual`: 2⁴⁸ bytes, about 256 terabytes, of address space per program.

**What a byte of memory physically is.** Memory chips hold each bit in a tiny circuit that is either charged or not; the CPU does not care how. What matters to you is that every mailbox takes about the same time to reach (that is what *random access* means), and that the CPU's registers are far faster than memory. A great deal of modern CPU design hides that gap; you will not need it for the programs in this book, but it explains why compilers try to keep values in registers.

**Architecture and implementation.** The list of instructions, registers, and rules that a program can rely on is the **architecture** (here: x86-64). How a particular chip carries them out, with how many stages, how many instructions at once, and in what order, is its **microarchitecture**, and it changes with every chip generation while the architecture stays the same. That is why a program written for a 2005 processor still runs on today's, and why this book can teach "the" instruction set from the Intel manual without knowing which chip you own. (Intel and AMD both implement x86-64; the manuals call the part both vendors agree on the architecture.)

**Why the kernel is in charge.** Dozens of programs run at the same time (the machine I am typing on is running 129 processes on 12 hardware threads). The kernel gives each program a turn on the CPU, switching so quickly that they appear to run together; this is **multitasking**. It also gives each program the illusion of having the whole address space to itself, and keeps programs out of each other's memory and away from the hardware. The CPU helps: it has a **privileged mode** for the kernel and a restricted one for programs, and the instructions that talk to hardware directly fault if a program tries them. So a program cannot write to the screen's memory or to a device's ports; it must ask. A **system call** is the sanctioned way in: the `syscall` instruction switches the CPU into the kernel's mode at an address only the kernel chose, and returns afterwards. (Older DOS-era programs, and the firmware programs of Part V, *could* touch hardware directly, because no operating system stood in the way.) Two related words: a **hardware interrupt** is a signal from a device ("a key was pressed") that makes the CPU stop what it is doing and run a kernel routine; a **software interrupt** (such as the old `int 0x80` of Chapter 2) is an instruction a program executes to do the same thing on purpose. `syscall` is a faster successor to the software-interrupt route.

> **Look it up.** [Intel SDM](https://cdrdv2.intel.com/v1/dl/getContent/671200) Vol. 1, Chapter 2 *Intel® 64 and IA-32 Architectures* (the architecture and its history) and Vol. 3A *System Programming Guide* (privilege levels, interrupts, and memory management: the part the kernel uses). Linux: `man 2 syscalls` lists every system call, and `man 2 syscall` explains the calling interface ([syscalls(2)](https://man7.org/linux/man-pages/man2/syscalls.2.html)).

## 1.4 Fetch, decode, execute: a program traced by hand

The CPU repeats the same three steps, billions of times a second:

1. **Fetch** the instruction at the address it is currently pointing to.
2. **Decode** it: work out what it asks for.
3. **Execute** it, then move on to the next instruction (unless the instruction said to jump elsewhere).

A special register, the **instruction pointer** (called `rip` on the processors we use), holds the address of the next instruction to fetch. After each instruction it moves forward to the one after. Debugging, in later chapters, is mostly *watching this cycle happen*.

(Real processors overlap and reorder many internal steps to run faster. For a single program, the result is always as if the instructions ran one after another, in order, and that is the model we use.)

Let us trace a real program by hand. It is only six instructions. You do not need to understand the notation yet; each line has a plain-English comment, and Chapters 2 and 4 explain the notation properly. The file is [`trace.asm`](trace.asm):

<!-- listing: trace.asm:10-15 -->
```gas
    mov rax, 2              # put the number 2 in the register called rax
    mov rbx, 3              # put the number 3 in the register called rbx
    add rax, rbx            # add: rax = rax + rbx
    mov rdi, rax            # copy rax into rdi: the exit status that the kernel reads
    mov rax, 60             # "which request?": 60 = exit
    syscall                 # hand control to the kernel
```

> **Look it up.** The meaning of each instruction is in the *Intel® 64 and IA-32 Architectures Software Developer's Manual*, Volume 2, the entries *MOV—Move*, *ADD—Add*, and *SYSCALL—Fast System Call* ([Intel SDM](https://cdrdv2.intel.com/v1/dl/getContent/671200)). You do not have to read them yet; just see that they exist, and that they are the authority. The request number 60 is explained in Chapter 2; the system call itself is `exit` (`man 2 _exit`, [_exit(2)](https://man7.org/linux/man-pages/man2/exit.2.html)).

### What the program looks like in memory

Before it runs, the program sits in memory as numbers, like everything else. This is what the six instructions look like once the assembler has turned them into machine code. (The listing is real: it was produced by the tool `objdump`, which you will use in Chapter 2.)

```text
 address    machine code (hex)        instruction
 0x401000   48 c7 c0 02 00 00 00      mov rax, 2        <--- rip points here when the program starts
 0x401007   48 c7 c3 03 00 00 00      mov rbx, 3
 0x40100e   48 01 d8                  add rax, rbx
 0x401011   48 89 c7                  mov rdi, rax
 0x401014   48 c7 c0 3c 00 00 00      mov rax, 60
 0x40101b   0f 05                     syscall
```

<!-- expect: objdump -d -M intel trace => 48 c7 c0 02 00 00 00 -->
<!-- expect: objdump -d -M intel trace => 48 01 d8 -->
<!-- expect: objdump -d -M intel trace => 0f 05 -->
<!-- expect: readelf -h trace => 0x401000 -->
Three things to see here:

- **The instructions are just bytes.** `48 01 d8` *is* "add rax, rbx" as far as the CPU is concerned. The text form (assembly) exists for people. A program called an **assembler** converts it to these numbers.
- **Instructions have different lengths**: 7, 7, 3, 3, 7, and 2 bytes. That is why each address in the list is not simply 1 more than the last. After fetching the 7-byte instruction at `0x401000`, the instruction pointer moves to `0x401007`.
- **Different assemblers may choose different encodings for the same instruction.** Our source said `mov rax, 2`, and `llvm-mc` (the assembler this book uses) emitted the 7-byte form that writes all 64 bits (`48 c7 c0 02 00 00 00`). Some assemblers, such as NASM, notice that the value is small and emit the 5-byte form that writes only the low half (`b8 02 00 00 00`), because writing the low half also clears the upper half. Both have the same effect. Chapter 4 explains why. Do not worry about it now.

### The trace

Now we run the cycle by hand. The columns on the right show the registers **after** each instruction runs. I took these numbers from a real run, using GDB to execute one instruction at a time and print the registers (you will do exactly this in Chapter 2).

| Step | `rip` before | Instruction | `rax` | `rbx` | `rdi` |
|---|---|---|---|---|---|
| (start) | `0x401000` | | 0 | 0 | 0 |
| 1 | `0x401000` | `mov rax, 2` | **2** | 0 | 0 |
| 2 | `0x401007` | `mov rbx, 3` | 2 | **3** | 0 |
| 3 | `0x40100e` | `add rax, rbx` | **5** | 3 | 0 |
| 4 | `0x401011` | `mov rdi, rax` | 5 | 3 | **5** |
| 5 | `0x401014` | `mov rax, 60` | **60** | 3 | 5 |
| 6 | `0x40101b` | `syscall` | the kernel takes over | | |

Read the table down the page and you are doing what the CPU does. Step 3 is the interesting one: `add rax, rbx` takes the 2 in `rax` and the 3 in `rbx`, and puts their sum, 5, back into `rax`. Step 4 *copies* the 5 into `rdi`: `mov` does not empty the source, so after step 4 both `rax` and `rdi` hold 5. Step 5 loads 60 into `rax`. Step 6, `syscall`, hands control to the kernel, which looks at `rax` (60 means "exit this program") and `rdi` (5 is the exit status) and ends the program.

After Chapter 2 you can run it:

<!-- run: ./trace; echo $? -->
```console
$ make && ./trace; echo $?
5
```

`echo $?` prints the exit status the program gave the kernel. It is 5, the sum. You have just followed a complete program from its first instruction to its last.

## 1.5 From text to a running program

You have now seen the same program in three forms. They are the stages of a chain:

```text
   what you write        what the tools produce                 what runs
   --------------        ----------------------                 ---------

   trace.asm   ---->  assembler  ---->  trace.o   ---->  linker  ---->  trace
   (assembly,         (llvm-mc)          (object file:               (executable file)
    text for people)                     machine code,                      |
                                         not yet runnable)                  | you type  ./trace
                                                                            v
                                                          the kernel loads it into memory
                                                                            |
                                                                            v
                                                          a running PROCESS: the CPU fetches,
                                                          decodes, and executes its instructions
```

- The **assembler** (we use `llvm-mc`) turns assembly text into machine code, in an **object file**.
- The **linker** (`ld`) combines object files into a single **executable** and decides where things go.
- When you type `./trace`, the shell asks the kernel to run the file. The kernel copies it into memory and points `rip` at its first instruction. The running program is called a **process**. (On Linux the request is the system call `execve`: see `man 2 execve`, [execve(2)](https://man7.org/linux/man-pages/man2/execve.2.html).)

Chapter 2 does this chain for real, and Chapter 24 opens up the object-file and executable formats.

### Levels of language

Assembly is one of several ways to tell a computer what to do. They differ in how far they are from the machine:

| Level | Example | Who translates it |
|---|---|---|
| **Machine code** | `48 01 d8` | no one: the CPU runs it directly |
| **Assembly language** | `add rax, rbx` | an *assembler*, almost one-to-one |
| **Compiled language** | C, Rust, Zig | a *compiler*, one line may become many instructions |
| **Interpreted language** | Python, JavaScript | an *interpreter*, itself a compiled program, runs your code |

Each higher level is more convenient and hides more. "Compiled" and "interpreted" differ in *when* and *how* the translation happens, not in what the CPU finally executes: it is always machine code. Assembly is the level where there is no hiding.

## 1.6 Why assembly? Why x86-64, Linux, and llvm-mc?

**Why assembly.** Because it hides nothing. You decide which register holds what, where data lives in memory, and exactly how your program asks the operating system for help. When you later read about a pointer, a stack frame, an integer overflow, or a buffer overflow in some other language, you will know what it is, because you have done it by hand.

**Why this particular machine.** Every processor family has its own instruction set, and assembly language is specific to it. We pick one and do it thoroughly:

| Choice | What it is | Why |
|---|---|---|
| **x86-64** | the instruction set of Intel and AMD processors (also called "AMD64" or "Intel 64") | it runs on most desktop and laptop PCs, and has decades of documentation |
| **Linux** | the operating system | its system-call interface is simple and well documented, and every tool we need is free |
| **llvm-mc** | the assembler (part of LLVM), with Intel syntax | one tool chain that can target many processors, free, and the same on Linux and Windows |
| **GDB** | the debugger | it lets us watch registers and memory change |

**Why `llvm-mc` and not NASM or GCC?** Most assembly tutorials, and many books, use **NASM**, so you will meet it again: its syntax differs from ours in small ways, and Appendix B §B.10 translates the common NASM idioms. This book uses LLVM's assembler, `llvm-mc`, for a practical reason: an LLVM tool chain built with all of its *backends* enabled can assemble for x86, ARM, RISC-V, AVR, and more with **the same tools** (`llvm-mc`, `llvm-objdump`, `llvm-objcopy`; `-triple=...` picks the machine). Part V of this book visits other processors, and with LLVM you install and learn one tool set instead of one per machine. GNU `as` (the assembler behind GCC) is excellent, but each target architecture needs its own separately built `as` and compiler, so supporting several machines means maintaining several tool chains. Appendix B §B.11 compares the three assemblers side by side. We still use the GNU linker `ld`, `make`, and GDB; `llvm-mc` produces ordinary ELF object files that they accept.

**If you learned 32-bit assembly:** this book is 64-bit. The ideas are the same, and the 32-bit register names (`eax`, `ebx`, ...) are still there as the lower halves of the 64-bit registers, but a few things differ: there are sixteen registers instead of eight, a pointer is 8 bytes, and a program calls the kernel with `syscall` rather than `int 0x80`. Chapter 2 shows the same program both ways, and Appendix C §C.8 compares them in detail.

(ARM processors, used in phones, Raspberry Pi boards, and Apple Silicon Macs, are a different instruction set. We meet one more, AVR, and a modern open one, RISC-V, in Part V. Seeing a second and third machine is how you learn what is general and what is specific to x86.)

> **Look it up.** Intel describes the history and the 64-bit architecture in the [Intel SDM](https://cdrdv2.intel.com/v1/dl/getContent/671200), Volume 1, §2.1 *Brief History of Intel® 64 and IA-32 Architectures*.

**What this book is not.** It is not a promise that you will write production software in assembly, and it does not cover every x86 instruction. It does not teach operating-system development, and it is not an electronics course. When a chapter shows a technique, it is to teach you how computers work, not to suggest you should write your next application this way.

## 1.7 What you will build

Learning by building one thing, over the whole book, beats learning from unconnected snippets. The running project is a **command-line character manager** for a tabletop role-playing game, inspired by **Old-School Essentials** (OSE). It starts as a program that prints a fixed text; it ends as a program that creates characters, rolls their ability scores with dice, edits them, keeps several of them, and saves and loads them from a file.

Here is a real taste of where the first chapters take you, the output of the character manager as it stands in Chapter 12:

```text
=== Character Sheet ===
Name:  Brannoc Thistledown
Class: Fighter    Level: 1
HP: 8/8   XP: 0
-----------------------
STR 10  (mod  0)
INT 12  (mod  0)
WIS 14  (mod +1)
DEX  9  (mod  0)
CON 15  (mod +1)
CHA 11  (mod  0)
```

The project grows in five **checkpoints**, each a complete working program:

```text
  A                B                    C                 D                    E
  |                |                    |                 |                    |
  fixed            interactive menu,    dice rolls,       several characters,  save and load,
  character        ability modifiers,   editing fields,   stored with a        error handling,
  sheet            checked input        functions         documented layout    tests, final audit
  (Ch. 4)          (Ch. 10)             (Ch. 11)          (Ch. 15)             (Ch. 26)
```

Not every chapter changes the project. Some chapters are independent exercises about a single idea.

> **Rules note.** The character sheet uses **simplified rules of this book's own**; they are not the rules of any published game, and no text or tables are copied from one. Old-School Essentials is a tabletop game published by Necrotic Gnome ([necroticgnome.com](https://necroticgnome.com/)); if you play, get the real rules from them. This book is an independent project and is not affiliated with or endorsed by the publisher. The names and numbers of characters in the examples are invented for this book.
>
> **A word on licensing.** The publisher explains how others may build on OSE on its page [Publishing for Old-School Essentials](https://necroticgnome.com/pages/publishing-for-old-school-essentials): an OSE Third-Party License for publishers, guidance on using the **Open Game License** to copy or adapt material from printings *before 2026*, and a newer license for the 2026 edition. This book uses only its own simplified rules and invented data and copies no OSE text or tables, so it does not rely on any of these. If you extend the project with real OSE tables or wording, read the license that applies to the printing you are using first, and include whatever notices it asks for. (This is a pointer, not legal advice.)

The game is only a vehicle. A character sheet happens to need everything programs need: text, numbers, decisions, repetition, lists, searching, sorting, storage, and files.

## 1.8 How the book works

### How a chapter is laid out

Almost every chapter follows the same pattern, so you always know where you are:

```text
 +----------------------------------------------------------------------+
 |  Objectives and prerequisites       what you will be able to do        |
 |  The idea                           definitions, then a picture        |
 |  An example you can run             with the exact output shown        |
 |  Observe it                         debugger, memory, registers        |
 |  OSE milestone                      (when the chapter changes the game)|
 |  Guided exercises                   small steps, with answers          |
 |  Independent challenge              only what the chapter taught       |
 |  A broken program                   find the bug, explain the cause    |
 |  Documentation exercise             find the answer in a real manual   |
 |  Summary and "other languages"      how this looks in C, Rust, Python  |
 +----------------------------------------------------------------------+
```

### The callouts

| You will see | It means |
|---|---|
| a blue **Look it up** box | where the official documentation for what was just introduced lives: a manual page, the LLVM or GDB manual, the Intel manual, the Linux ABI. When an official source exists, the book cites *it*, not a blog. |
| a yellow **Simplified rule** or **Rules note** box | the OSE rules here are this book's own simplifications |
| a green **Cheat sheet** box | a pointer to the part of Appendices B to E that summarizes what you are using |
| **Broken program** sections | a program with a bug: you find it with the debugger and explain the cause |

### Broken programs and solutions

From Chapter 2 on, many chapters include a program with a deliberate bug, such as an off-by-one error, a crash, a stack that is out of balance, or an overflowing buffer. The task is *not* to fix it, but to find **why** it behaves as it does, using a debugger, and to write that down. Fixing a bug you do not understand teaches almost nothing; explaining it teaches a lot.

The solutions are kept apart so you can avoid them while you work:

```text
 assembly-first/
 |-- chapters/NN-name/        the text and the examples of each chapter
 |-- projects/                the OSE character manager and its checkpoints
 |-- exercises/solutions/     answers to the exercises  (SPOILERS)
 |-- debugging/broken/        the programs with bugs
 |-- debugging/solutions/     explanations and fixes     (SPOILERS)
 |-- appendices/ reference/   setup, references, quick-lookup material
```

### Practicing well

- **Type the examples** rather than only reading them; then change one thing and predict the result before you run it.
- **Predict, then check.** Write down what you expect the registers to hold, then look in GDB. When you are wrong, you have found something worth understanding.
- **Break things on purpose.** Remove a line. Change a number. See what happens. The exercises often ask you to.
- **Do the documentation exercises.** They feel slow at first and they are the skill that matters most at the end of the book.

## 1.9 A map of the book

The book has five parts, 27 chapters, and appendices. This is the whole route; do not worry if some terms are unfamiliar yet. Each is introduced when it is needed.

### Part I — First Contact with the Machine

| Ch. | Title | What you do |
|---|---|---|
| 1 | What Is a Program? | the CPU, memory, and the operating system; trace a program by hand (this chapter) |
| 2 | Set Up and Run Your First Program | install the tools, assemble, link, run, and look inside an executable; first steps in GDB |
| 3 | Numbers and Bits | binary, octal, hexadecimal and conversions between them, hex arithmetic, signed numbers, overflow, and byte order |
| 4 | Registers, Memory, and Instructions | the general-purpose registers, operands, and arithmetic; **checkpoint A** |

### Part II — Learning to Program

| Ch. | Title | What you do |
|---|---|---|
| 5 | Decisions and Flags | comparisons and conditional jumps; ability modifiers |
| 6 | Loops and the Main Loop | repetition, loop invariants, an interactive menu |
| 7 | Arrays and Memory Layout | indexing, bounds, and lookup tables |
| 8 | Text and Strings | ASCII, UTF-8, strings, and printing numbers |
| 9 | Functions and the Stack | calls, stack frames, and the calling convention |
| 10 | Interactive Input and Validation | reading input safely, a decimal and hex converter; **checkpoint B** |
| 11 | Randomness and Dice | random numbers, fair dice, and a repeatable test strategy; **checkpoint C** |

### Part III — Building Abstractions

| Ch. | Title | What you do |
|---|---|---|
| 12 | Records and Structures | field offsets, alignment, and passing pointers |
| 13 | Algorithms and Complexity | searching, sorting basics, correctness, and cost |
| 14 | Dynamic Memory | allocating memory, ownership, lifetime, and growing storage |
| 15 | Data Structures | stack, queue, dynamic array, and linked list; **checkpoint D** |
| 16 | Data-Oriented Design | arrays of structures versus structures of arrays, hot and cold fields, cache lines, measured with `perf`; why Zig's `MultiArrayList` looks the way it does |
| 17 | Files and Persistence | file descriptors, partial reads and writes, a documented text save format, safe saving (write, flush, rename), and loading a file defensively |

### Part IV — Seeing and Fixing What Happens

| Ch. | Title | What you do |
|---|---|---|
| 18 | Debugging Systematically | the debugging method, LLDB in depth (conditional breakpoints, watchpoints, command files), crashes and core files, shrinking failing inputs, assertions and invariant checks, and revisiting earlier bugs |
| 19 | Documentation as a Programming Skill | manual pages, headers, the Intel manual, ABI documents, and the tools' own help: finding answers yourself, testing a doubtful manual by experiment, and writing documentation that stays true (a manual page for the OSE manager) |
| 20 | Object Files, Linking, and Executables | ELF, symbols, relocations, and static versus dynamic linking |
| 21 | C Foreign Function Interface and Compiler Output | calling C from assembly and assembly from C; reading what compilers produce; optional project on Windows |
| 22 | Finish and Audit the OSE CLI | audit (input, exit statuses, memory, conventions), refactor, document, and list the limits; **checkpoint E** |

### Part V — Beyond Linux (short capstone chapters)

| Ch. | Title | What you do |
|---|---|---|
| 23 | Legacy BIOS: A Bootable Interactive Program | real mode and a program that boots without an operating system, in QEMU |
| 24 | UEFI: A Modern Firmware Application | the firmware services of a modern PC |
| 25 | Arduino Uno R3: Physical Input and Output | the AVR instruction set and a hardware reaction timer |
| 26 | RISC-V in QEMU | a new instruction set, a calling convention, and a serial command interface |
| 27 | Where to Go Next | how to approach any new machine, manual, or language |

### Appendices

| | |
|---|---|
| A | Linux, WSL, and virtual-machine setup; troubleshooting; tested versions |
| B | **Cheat sheet:** assembler instructions and directives, each with a tested example; Intel versus AT&T notation; converting from NASM |
| C | **Cheat sheet:** x86-64 registers (64/32/16/8-bit), flags, conditional jumps, the stack, and calling conventions |
| D | **Cheat sheet:** Linux system calls, constants, errors, and manual-page navigation |
| E | **Cheat sheet:** GDB and LLDB commands, `make`, `llvm-mc`, `ld`, `objdump`, `readelf`, and compiler output |
| F | ASCII and extended ASCII tables |
| G | Firmware and hardware references |
| H | Solutions and hints policy; a troubleshooting checklist |

**The cheat sheets.** Appendices B, C, D, and E are quick-reference pages meant to be kept open while you work: the registers and what each is for, the instructions with an example of each, the system calls and their numbers, and the debugger commands (for both GDB and LLDB). Every example in them was run, not just written down. The chapters point to them at the moment they become useful, in a green **Cheat sheet** box.

**The independence gradient.** Early chapters walk you through everything. Middle chapters give partial implementations. In the last parts you get requirements and references and work out the rest. The goal is not to hand you answers, but to leave you able to read an unfamiliar manual and program a new machine: the point of the whole book.

## 1.10 What you need

A computer that can run **Linux for x86-64**, a text editor, and an internet connection for the installation. You do not need to know Linux yet; Chapter 2 introduces the few commands you need.

| Your computer | How you get Linux |
|---|---|
| Linux on an Intel or AMD processor | You already have it |
| **Windows** 10 or 11 | **WSL** (Windows Subsystem for Linux), set up in Chapter 2 |
| **Mac with an Intel processor** | a virtual machine with **VirtualBox** |
| **Mac with Apple Silicon** (M1 and later) | a virtual machine in **UTM**, which *emulates* an x86-64 PC |

Chapter 2 §2.1 has the setup, and Appendix A has the details, the official documentation links, and troubleshooting. Part V uses QEMU on your Linux machine for the BIOS, UEFI, and RISC-V programs; the Arduino chapter needs a real Arduino Uno R3 board and a few cheap components, and is the only part of the book that needs extra hardware.

## 1.11 Conventions

In the code you will see:

```console
$ llvm-mc --version | head -2   # a line starting with "$" is typed at the Linux prompt (omit the "$")
LLVM (http://llvm.org/):         # a line without "$" is output
(lldb) si                      # a line starting with "(lldb)" is typed inside the debugger ("(gdb)" for GDB)
```

```gas
    mov rax, 2                 # in assembly, a # starts a comment for human readers
    add rax, rbx               # "rax" and "rbx" are register names
    mov rsi, 0x402000          # numbers starting with 0x are in hexadecimal (Chapter 3)
```

A few more notes:

- Filenames and instructions in the text appear `like this`.
- **Output is real.** Where the book shows the output of a program, it was produced by running it. Memory addresses and a few messages vary between computers and tool versions; the book says so where it matters, and Appendix A lists the versions the book was tested with.
- **Copying code.** I want you to type the early examples, because typing is how the instructions stick. But when you do copy, the formatting should survive. Every example is a real file in the book's repository (the chapter folders); copy from those and nothing is lost. The book also comes as an HTML edition, which copies exactly. Some PDF viewers collapse runs of spaces when you copy, which squashes the indentation and the aligned comments; the PDF itself holds the correct text, and a different viewer (or `pdftotext -layout`) shows it.
- **Hexadecimal** numbers start with `0x`. You will learn to read them in Chapter 3.
- Instructions are written in **Intel syntax**: the destination comes first, as in `mov rax, 2` (put 2 *into* rax). Another notation, AT&T, writes it the other way round; we meet it in Chapter 25.

### Words to know

These words come up constantly. Each is defined properly when it first matters; this is a first look.

| Word | Meaning |
|---|---|
| **bit, byte** | a bit is a 0 or a 1; a byte is eight bits (a number from 0 to 255) |
| **register** | a tiny storage slot inside the CPU; the CPU works on registers |
| **memory, address** | the long row of numbered byte-sized cells, and a cell's number |
| **instruction** | one tiny command the CPU can execute |
| **machine code** | instructions as numbers: what the CPU actually runs |
| **assembly language** | machine code written as readable text |
| **assembler, linker** | tools that turn assembly into machine code and combine the pieces into a program |
| **executable, process** | the program file on disk, and a copy of it currently running |
| **operating system, kernel** | the software that manages the machine; its core |
| **system call** | a request from a program to the kernel |
| **debugger** | a tool that lets you stop a program and look inside it |
| **ABI** | the agreed rules for how pieces of compiled code talk to each other |

## 1.12 Check yourself

1. What is the difference between a register and a memory address?
2. What does the instruction pointer hold? What happens to it after each instruction?
3. Why can't a program write to the screen directly?
4. In the trace of §1.4, suppose the second instruction were `mov rbx, 10`. What would the registers hold after each step, and what would the exit status be?
5. Put these in order: *the kernel runs the program; you write `trace.asm`; the linker produces an executable; the assembler produces an object file.*
6. Name one thing that is the same, and one that is different, between machine code and assembly language.

(Answers are in `exercises/solutions/ch01/answers.md`; try first.)

## 1.13 Summary

- A program is a list of tiny instructions. Instructions and data are both just numbers in memory.
- The CPU, with its registers, executes instructions; memory holds instructions and data; the operating system provides services through system calls.
- The CPU endlessly fetches, decodes, and executes, guided by the instruction pointer. You can follow it by hand.
- Source text becomes a running program through an assembler, a linker, and the kernel's loader.
- Assembly is readable machine code. We use it to see what every other language is hiding.
- The book builds one project, a character manager, in five checkpoints, and has a consistent structure: run it, observe it, break it, look it up.

## 1.14 Transfer

Every language you will ever use eventually becomes machine code like this. "Compiled" and "interpreted" differ in *when* and *how* that happens, not in what the CPU finally runs. Even an interpreter is an ordinary program: on this machine `file` reports that `/usr/bin/python3` is an `ELF 64-bit LSB executable, x86-64`, the same kind of file you will build yourself in Chapter 2.

Each chapter from here on ends with a short look at how its idea appears in C, Rust, Zig, and Python. Every one of those sections was **built and run**, not just written down: the sources and their recorded output are in [`reference/language-checks/`](../../../reference/language-checks/) (`make` there reruns them, and `results.txt` holds the last run). They were tested with GCC 15.2, rustc 1.99.1, Zig 0.17.0, and Python 3.14.4 on Ubuntu 26.04; other versions may behave differently.

**OSE milestone:** none. This chapter is independent.
