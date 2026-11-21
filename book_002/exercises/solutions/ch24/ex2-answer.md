# Chapter 24, exercise 2: decoding an entry by hand

In `xxd out/demo/one.zpk` the second entry starts at offset 0x9f (the byte `08` after the first entry's data):

```text
08 74 69 6e 79 2e 74 78 74 | 00 | 00 00 00 03 | 00 00 00 03 | 7a 7a 6f ed | 68 69 0a
nl  t  i  n  y  .  t  x  t   meth  raw (BE)=3   stored (BE)=3  CRC (LE)      data
```

- name length 8, name `tiny.txt`; method 0 (stored); raw length 3 and stored length 3 (**big endian**: `00 00 00 03`);
- CRC bytes `7a 7a 6f ed`, **little endian** = `0xed6f7a7a`, which is `zlib.crc32(b"hi\n")`.

(The checker recomputes it and finds the entry at that offset.)
