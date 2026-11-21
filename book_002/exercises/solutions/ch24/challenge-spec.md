# Chapter 24, independent challenge: the QSB specification

Recovered from `mystery1.qsb` and `mystery2.qsb` only; `qsb_parse.py` is the parser (it prints exactly `challenge-expected-*.txt`).

| offset | size | field | notes |
|---|---|---|---|
| 0 | 6 | magic | `d7 51 53 42 0d 0a`: high-bit byte, `QSB`, CR LF |
| 6 | 1 | version | 3 |
| 7 | | items | a sequence of `tag` (u8), `length` (unsigned LEB128 varint, 7 bits per byte, low group first, high bit = more), `value` (`length` bytes) |
| end-6 | 6 | trailer | tag `ff`, length `04`, then Adler-32 (u32 **little endian**) of every byte before the trailer |

Tags seen: 1 string (UTF-8), 2 unsigned integer (the *value* is itself a varint: 300 is `ac 02`), 3 list (the value is more items, recursively),
4 raw bytes, 5 boolean (one byte, 0 or 1). How it was found: `crcfind.py out/mystery1.qsb <offset of the last 4 bytes>` reports Adler-32 over bytes `0..len-7`
(the file minus the trailer), little endian; the numbers 127, 128 and 16384 in `mystery2.qsb` show up as `7f`, `80 01` and `80 80 01`, which is a
7-bits-per-byte varint (a fixed-width field would not change length).

**Not determinable from two files:** whether tags other than 1 to 5 exist (the parser rejects them); a maximum nesting depth; whether a string must be valid UTF-8
(both samples are); whether lengths may be written with unneeded continuation bytes (non-canonical varints), and whether a reader should accept them.
