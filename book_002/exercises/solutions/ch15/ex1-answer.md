# Chapter 15, exercise 1: the map of the process (`out/elfdemo_nopie`)

Program headers (`python3 elfparse.py out/elfdemo_nopie phdrs`): four `LOAD` segments.

| Segment | vaddr | filesz | memsz | flags |
|---|---|---|---|---|
| 1 | 0x400000 | 0x5b8 | 0x5b8 | R |
| 2 | 0x401000 | 0x1fd | 0x1fd | R E |
| 3 | 0x402000 | 0x1a0 | 0x1a0 | R |
| 4 | 0x403dd8 | 0x260 | 0x388 | RW |

- The image reaches from `0x400000` to `0x403dd8 + 0x388 = 0x404160`: **0x4160 = 16,736 bytes** (four pages and a few bytes: pages are 0x1000).
- The loader zero-fills `0x388 - 0x260 = 0x128 = 296` bytes.
- Which sections account for it? `.bss` is 0x120 (288) bytes at `0x404040` (a `NOBITS` section). The segment's file part ends at `0x404038` (0x403dd8 + 0x260); `.bss` starts at `0x404040` because it is 32-byte aligned: the remaining **8 bytes** are the alignment gap, also zero-filled. 288 + 8 = 296.
- `scratch` (256 bytes) is the biggest part of `.bss`; the rest is `greet_count` and `greet_banner` (the COPY relocations, 4 + 8 bytes with alignment) and `completed.0`.

`check_ch15.py` re-derives each number from the program header table and the section table.
