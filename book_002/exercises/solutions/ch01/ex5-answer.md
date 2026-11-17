# Chapter 1, exercise 5: static only

`strings -t x hello-secret | grep open-sesame` prints ` 2027 open-sesame`: the string is at **file offset 0x2027**. `objdump -d` shows `mov esi,0x402027`: the code uses **virtual address 0x402027**. The difference, **0x400000**, is the address at which the loader maps the beginning of the file. `readelf -l hello-secret` shows it: the first `LOAD` segment has file offset `0x0` and virtual address `0x400000`, and the one that holds `.rodata` has offset `0x2000` and address `0x402000`. So *virtual address = file offset + 0x400000* for this non-PIE executable.

(`readelf -S` agrees: `.rodata` is at address `0x402000`, file offset `0x2000`, size `0x58`; the string is `0x27` bytes into it.) Chapter 14 explains why the two numbers are different kinds of thing, and why it is not always a constant difference.
