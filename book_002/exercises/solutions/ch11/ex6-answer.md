# Chapter 11, exercise 6 - predict the padding

Rule: a field starts at the next multiple of its own size (its alignment); the structure's size is rounded up to the alignment of its strictest field.

```
struct a { char c; double d; char e; int f; };    c@0   d@8   e@16  f@20   size 24  (d needs 8: 7 bytes of padding after c; e@16, f needs 4 -> 20; 24 = 20+4, already a multiple of 8)
struct b { double d; int f; char c; char e; };    d@0   f@8   c@12  e@13   size 16  (the same fields, sorted by size: 14 bytes of data, 2 of tail padding)
struct c { char c; short s; char e; long l; short t; };   c@0 s@2 e@4 l@8 t@16 size 24  (e@4 then a 3-byte hole before l; t@16, then 6 bytes of tail padding)
```

The same four fields cost 24 bytes in `a` and 16 in `b`: ordering the fields largest first removes the holes (Book 1, Chapter 12). `check_ch11.py` compiles and runs `padding.c` and compares with these numbers and with `ptype /o`.
