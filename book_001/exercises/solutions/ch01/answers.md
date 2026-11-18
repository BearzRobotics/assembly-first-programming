# Chapter 1 — answers  (SPOILERS)

1. A **register** is a tiny storage slot *inside the CPU* that holds one number the CPU is working on now (`rax`, `rbx`, ...). A **memory address** is the *number of a cell* in the long row of byte-sized cells in RAM; the cell at that address holds the data. A register holds a value; an address says *where* a value is.
2. The instruction pointer (`rip`) holds the **address of the next instruction to fetch**. After each instruction it moves forward to the one after it (by that instruction's length), unless the instruction was a jump or call, which sets it elsewhere.
3. Only the operating system's kernel is allowed to control the hardware. A program asks the kernel (a *system call*) to do it on its behalf, so that programs cannot interfere with each other or with the machine.
4. With `mov rbx, 10`: after step 1 `rax = 2`; after step 2 `rbx = 10`; after step 3 `rax = 12`; after step 4 `rdi = 12`; after step 5 `rax = 60`. The exit status is **12** (checked by running the modified program).
5. You write `trace.asm` → the assembler produces an object file → the linker produces an executable → the kernel runs the program.
6. Same: both describe exactly the same instructions (almost one assembly line per machine instruction). Different: machine code is numbers the CPU runs directly; assembly is text for people that an assembler must translate.
