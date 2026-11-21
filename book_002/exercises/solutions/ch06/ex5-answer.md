# Chapter 6, exercise 5 - the graph of `apply_fee`

`ReBlocks FUN_004011cd` prints 8 blocks. The graph (`4011cd` is the entry; `4011f9` the single exit):

```text
4011cd --fall--> 4011d7 --fall--> 4011f4 --fall--> 4011f9 (exit)           the fee is paid: the return value is the fee
   |                |
   |                +--jl---> 40120f --fall--> 401219 --jmp--> 4011f9      cannot pay: puts("Insufficient funds"), eax = -1
   +--jne---> 4011fe --fall--> 401208 --jmp--> 4011f9                      frozen: puts("Account frozen"), eax = -2
```

**Three paths reach the exit block** (the edges into `4011f9`: one fall-through and two jumps), which is the three return values: `fee`, `-1` and `-2`. `check_ch06.py` checks that there are 8 blocks, one block without a successor (the exit) and exactly three edges into it.
