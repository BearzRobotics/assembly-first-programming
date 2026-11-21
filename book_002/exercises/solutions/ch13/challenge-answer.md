# Chapter 13, independent challenge - the stack machine

`switches.py out/vm 5` finds one switch: ten cases, table at `0x2030`; `reltable.py` gives each case's address. Each handler, read from the code, and the instruction set:

| opcode | name | operand | effect on the stack and the program counter |
|---|---|---|---|
| 0 | HALT | - | stop; the result is the top of the stack (0 if it is empty) |
| 1 | PUSH | 1 byte | push the operand (0 to 255) |
| 2 | ADD | - | pop b, pop a, push a + b |
| 3 | SUB | - | pop b, pop a, push a - b |
| 4 | MUL | - | pop b, pop a, push a * b |
| 5 | DUP | - | push a copy of the top |
| 6 | SWAP | - | exchange the top two |
| 7 | JNZ | 1 byte, signed | pop; if it is not zero, jump by the operand, counted from the instruction after JNZ; always skip the operand |
| 8 | OUT | - | pop and print `out N` |
| 9 | NEG | - | negate the top |

Any other opcode prints `bad opcode XX at N` and the result is -1. The program runs at most 200 steps; at the end of the code or the step limit the result is the top of the stack. Examples: `010501030200` is PUSH 5, PUSH 3, ADD, HALT: `result 8`. `01030501ff070008` pushes 3, DUPs... (see `check_ch13.py`, which runs these and 200 random programs against a model of this table).
