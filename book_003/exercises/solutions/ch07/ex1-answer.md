# Chapter 7, exercise 1: reading the layout

Before the request the free block is at +128 and is 304 bytes long (the merge of the 200- and 50-byte blocks: 224 + 80).

- The block's first payload address would be `+128 + 16 = +144` (header 16 bytes).
- The request asks for alignment 64. The buffer is aligned to 256, so offsets and addresses agree modulo 64. The next multiple of 64 at or above +144 is **+192**.
- A block header must sit 16 bytes before the payload: at +176. Everything from +128 to +176 (**48 bytes**) is therefore in front of the new block. 48 is at least the smallest legal block (32: 16 of header, 16 for the two free-list links), so the front stays in the free list as its own block.
- The new block holds 10 requested bytes: 10 is rounded up to 16, plus 16 of header, so it is **32 bytes** (the minimum).
- What remains after it, from +208, is 304 - 48 - 32 = **224 bytes**, free.

The allocation cannot simply start at +128: its payload would be at +144, which is 16 mod 64.

The special case in `fit` covers a gap of exactly 16 bytes: that cannot be a block (the minimum is 32), so the code moves the payload to the next multiple of 64 instead of leaving 16 unusable bytes.

Evidence: `alloctool layout` prints
```
  +0128     48 bytes  free
  +0176     32 bytes  used
  +0208    224 bytes  free
```
