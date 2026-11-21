# Chapter 5, exercise 3: a jump table

`objdump -s -j .rodata out/cdemo_o1` shows the table at `0x402008`: five 8-byte entries `0x401203`, `0x401221`, `0x401209`, `0x40120f`, `0x401215`. Slot 2 is `0x401209`, and at that address the code is `mov eax,0x23` / `ret`: `pick(2)` returns `0x23` = 35, which is `case 2: return 35`. The table is **not in case order in the code**: case 1's code (`0x401221`) was placed after the default.
