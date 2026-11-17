# Chapter 17, exercise 1: FNV-1a of "a" by hand (SPOILER)

```text
start            h = 0x811c9dc5
XOR the byte     h = 0x811c9dc5 ^ 0x61            = 0x811c9da4
multiply by the prime 0x01000193 = 2^24 + 0x193, so  h * 0x01000193  =  (h << 24) + h * 0x193   (mod 2^32)
    h << 24      = 0xa4000000        (only the low byte, 0xa4, survives a shift by 24 in 32 bits)
    h * 0x193    = 0x400c292c        (h * 403, keeping the low 32 bits)
    sum          = 0xe40c292c
```

`FNV-1a("a") = 0xe40c292c`, which is also the published test vector that `hash_test` checks.

The home slot is the low bits of the hash, `hash AND (slots - 1)`: for 16 slots, `0xe40c292c & 15 = 0xc = 12`; for 32 slots, `& 31` is still 12 (bit 4 of 0x...2c is 0); for 256 slots, `& 255 = 0x2c = 44`. Check: `printf 'p a 1\nt\n' | ./words` prints `slot 12: hash e40c292c row 0 a`.

The point: the same hash gives a different home slot when the table grows, which is why growing must place every entry again (§17.5).
