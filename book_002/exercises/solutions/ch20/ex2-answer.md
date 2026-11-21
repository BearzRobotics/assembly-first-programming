# Chapter 20, exercise 2: who changes `counter`?

A hardware watchpoint (`watch counter`) stops with `Old value = 100`, `New value = 118` and the position `samples/dbgdemo.c:33`. The writing line is 32 (`counter += sum;`, 100 + 3 + 6 + 9); a hardware watchpoint reports after the instruction that wrote has completed, so the program counter is already at the next source line. (GDB also prints the final exit status 18 in octal: `022`.)
