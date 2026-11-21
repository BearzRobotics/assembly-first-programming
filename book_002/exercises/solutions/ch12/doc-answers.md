# Chapter 12, documentation exercise - `ptype /o` and bit-fields

The GDB manual (Examining the Symbol Table: `ptype`, the `/o` flag) says the option prints offsets and sizes of the fields and the holes between them. The experiment (`doc1-bitfield.c`: `struct flags { unsigned a:3; unsigned b:5; unsigned c:12; int x; }`) shows what it does for **bit-fields**: the offset column becomes `BYTE: BIT`, the position of the field's first bit,

```
/*      0: 0   |       4 */    unsigned int a : 3;
/*      0: 3   |       4 */    unsigned int b : 5;
/*      1: 0   |       4 */    unsigned int c : 12;
/* XXX  4-bit hole       */
/* XXX  1-byte hole      */
/*      4      |       4 */    int x;
```

`a` starts at byte 0, bit 0; `b` at bit 3 of byte 0; `c` at byte 1, bit 0 (bits 8 to 19); then there are 4 bits unused in byte 2 and the whole of byte 3 before `x` at byte 4. The size column shows the size of the declared type (4 for an `unsigned int`), not the width of the field. Total size 8.
