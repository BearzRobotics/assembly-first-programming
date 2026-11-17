# Chapter 11, exercise 1 - the fields nobody reads

`main` (`0x40144b`) builds the first record on its stack, at `rsp+0xe0`, before it calls anything:

```
401481:  mov DWORD PTR [rsp+0xe0],0x1            offset 0    4 bytes   value 1                       id
40148c:  mov BYTE  PTR [rsp+0xe4],0x7            offset 4    1 byte    value 7                       kind
401494:  mov WORD  PTR [rsp+0xe6],0x3            offset 6    2 bytes   value 3 (= the +6 the loop read) qty
40149e:  mov QWORD PTR [rsp+0xe8],0x746c6f62     offset 8    8 bytes   "bolt" (62 6f 6c 74, little-endian)   the start of name[12]
```

(The `rep stos` before them zeroes the record's other bytes: the rest of `name` and the padding.) So:

| field | offset | width | value in record 0 | evidence |
|---|---|---|---|---|
| `id` | 0 | 4 | 1 | `mov DWORD PTR [rsp+0xe0], 1` |
| `kind` | 4 | 1 | 7 | `mov BYTE PTR [rsp+0xe4], 7` |
| (hole) | 5 | 1 | - | nothing is written there: padding, because the next field is a 2-byte one and must be even-aligned |
| `qty` | 6 | 2 | 3 | `mov WORD PTR [rsp+0xe6], 3`, and `total_value` reads `[rax+6]` as a word |
| `name` | 8 | >= 8 | `bolt` | a quad word of ASCII; the length (12) is not visible here: `price` starts at 0x18, which leaves 16 bytes with the 4-byte hole at the end |
| `price` | 0x18 | 8 | 0.25 | `total_value` reads `[rax+0x18]` as a double |

The checker `check_ch11.py` re-reads the stores from the disassembly and compares the offsets with the answer key (`ptype /o struct item`).
