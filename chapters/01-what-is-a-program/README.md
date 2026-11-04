# Chapter 1 — What Is a Program?

**Prerequisites:** You can use a computer and a terminal window. Nothing else.

**By the end of this chapter you can:**
- Say what a CPU, memory, and an operating system each do.
- Describe the fetch–decode–execute cycle in your own words.
- Explain why this book starts with assembly language.

## 1.1 A program is a list of instructions

A **program** is a list of very small instructions that a computer carries out one after another. Each instruction does something tiny: copy a number, add two numbers, compare two numbers, jump to a different place in the list.

Everything you have ever done on a computer (a game, a web page, a video) was, underneath, a very long list of these tiny steps.

## 1.2 The three players

**The CPU** (central processing unit) executes instructions. It is fast but has almost no storage of its own. It has a handful of tiny storage slots called **registers**, which hold the numbers it is working on right now. You will meet them in Chapter 4.

**Memory** (RAM) holds the program's instructions and its data. Think of it as a very long row of numbered mailboxes. Each mailbox holds one **byte** (a small number from 0 to 255), and its number is called its **address**.

**The operating system** (here, Linux) manages the machine. A program cannot directly touch the screen, the keyboard, or files. It asks the operating system to do so on its behalf, using a **system call**. You will make your first system call in Chapter 2.

```text
        +-----------+   addresses    +-------------------+
        |    CPU    | <------------> |      Memory       |
        | registers |  read / write  | 0: 72  1: 101 ... |
        +-----------+                +-------------------+
              |
              | system calls
              v
        +-----------------------+
        |   Operating system    | ---> screen, keyboard, files
        +-----------------------+
```

## 1.3 Fetch, decode, execute

The CPU repeats the same three steps forever:

1. **Fetch** the instruction at the address it is currently pointing to.
2. **Decode** it: work out what it asks for.
3. **Execute** it, then move on to the next instruction (unless the instruction said to jump elsewhere).

A special register, the **instruction pointer**, holds the address of the next instruction. Debugging in later chapters mostly means watching this cycle happen.

## 1.4 Why assembly?

A CPU only understands **machine code**: instructions encoded as numbers. **Assembly language** is machine code written in readable text, with nearly one line of assembly for each machine instruction. A program called an **assembler** converts the text to numbers.

You will probably not write most of your future software in assembly. We start here because assembly hides nothing. You decide which register holds what, where data lives in memory, and exactly how your program asks the operating system for help. Once you have seen those mechanics directly, languages like C, Rust, Python, and Zig make much more sense, because you know what they are doing for you.

This book uses **x86-64** (the instruction set of most desktop and laptop CPUs), the **NASM** assembler, and **Linux**.

**Before Chapter 2:** you will need a Linux environment. Windows users install WSL (Windows Subsystem for Linux), which Chapter 2 §2.1 walks through step by step.

## 1.5 Summary

- A program is a list of tiny instructions.
- The CPU executes them using registers; memory holds instructions and data; the operating system provides services through system calls.
- The CPU endlessly fetches, decodes, and executes.
- Assembly is readable machine code, and learning it teaches what every other language is hiding.

## 1.6 Check yourself

1. What is the difference between a register and a memory address?
2. What does the instruction pointer hold?
3. Why can't a program write to the screen directly?

## 1.7 Transfer

Every language you will ever use, from Python to Rust, eventually becomes machine code like this. "Compiled" and "interpreted" differ in *when* and *how* that happens, not in what the CPU finally runs.

**OSE milestone:** none. This chapter is independent.
