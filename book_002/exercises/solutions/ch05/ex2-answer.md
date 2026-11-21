# Chapter 5, exercise 2: a structure from offsets

Evidence from `field`: a 4-byte signed integer at offset 4, a 2-byte unsigned at 8, a 1-byte `char` at 13 (`0xd`).

```c
struct rec {
    /*  0 */ uint32_t unknown0;      /* 0..3: never read by this function: there must be something here */
    /*  4 */ int32_t  balance;
    /*  8 */ uint16_t flags;
    /* 10 */ char     name[...];     /* 10..: name[3] is at 13; the length is not known */
};
```

Nothing tells us what is at offsets 0 to 3 (it was `id`) or how long `name` is (12 bytes, and the structure is padded to 24). Padding: none is required between 4 and 8 or between 8 and 10 (a `char` array needs no alignment), but the *total* size must be a multiple of 4 because of the 4-byte fields: with `name[12]` that is 22 rounded up to 24. The function shows only three of the fields: **a function never shows you the parts of a structure it does not use.** `check_ch05.py` verifies the three offsets and sizes against the real function and against `ctypes`.
