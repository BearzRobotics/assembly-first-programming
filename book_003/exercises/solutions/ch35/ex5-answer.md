# Exercise 5: splitting linear addresses

A 32-bit linear address without PAE is 10 bits of page-directory index, 10 bits of page-table index and 12 bits of offset.

| address | directory index | table index | offset |
|---|---|---|---|
| 0x00800000 | 2 | 0 | 0x000 |
| 0x00BFF123 | 2 | 1023 | 0x123 |
| 0x00401000 | 1 | 1 | 0x000 |

The first is the page the kernel touches: directory entry 2 points at `table_demand`, whose entry 0 is "not present" until the
page-fault handler fills it in.  The second is the last byte-range of the demand region (one 4 MiB directory entry covers 0x800000 to
0xBFFFFF).  The third is NOT in the demand region and NOT identity-mapped by the kernel (the kernel maps only directory entries 0
and 2): touching it would fault, and the handler would answer `unhandled page fault` and exit with code 2.

```values
a_dir = 2
a_table = 0
a_offset = 0x000
b_dir = 2
b_table = 1023
b_offset = 0x123
c_dir = 1
c_table = 1
c_offset = 0x000
```
