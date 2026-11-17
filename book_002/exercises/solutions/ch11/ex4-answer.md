# Chapter 11, exercise 4 - the tags

From `shape_measure` (`0x4013ec`) alone:

| tag value | what the code does | reads | meaning |
|---|---|---|---|
| 1 | `cmp eax,0x1` | one double at +8 (`movsd xmm1,[rdi+8]`), squared and multiplied by a constant (3.14159 at `0x4020b0`) | circle: area from the radius |
| 2 | `cmp eax,0x2` | doubles at +8 and +0x10, multiplied | rectangle: area |
| 3 | `cmp eax,0x3` | ints at +8, +0xc, +0x10, +0x14: two differences, each made non-negative (`neg` + `cmovs`/`cmovns`), added | segment: Manhattan length |

The tag is a 4-byte int at offset 0. **Every other value of the tag** (0, 4, 5, ...) falls through all three comparisons and returns the constant at `0x4020a8`, which is -1.0: an error value, not an arm. The union starts at 8 (not 4) because its widest-aligned member is a double; it is 16 bytes (the biggest arm), so the record is 24 bytes.
