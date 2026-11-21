# Chapter 7, independent challenge - c1, c2, c3

Reports in the style of Chapter 6's investigation reports.

**c1** (`unsigned c1(unsigned)`). *Saw:* a shift right by 16 and an `xor` with the original; an `imul` by the constant `0x45d9f3b`; the same shift-and-`xor` again. *Concluded:* a hash "finalizer" that mixes the high bits into the low bits, multiplies, and mixes again. *Checked:* [`challenge-solutions.c`](challenge-solutions.c) agrees with the original for all 2^32 inputs.

**c2** (`int c2(const int *a, int n)`). *Saw:* a load of the first element; a loop from index 1 with a signed comparison (`cmovg` or a `jle` over a move); gcc at `-O3` and clang at `-O2` use `pcmpgtd` and `pand`/`pandn` (an SSE2 maximum: SSE2 has no signed 32-bit `max`) on four elements at a time. *Concluded:* the maximum of the array, `n >= 1`. *Checked:* equal on 200,000 random arrays of length 1 to 50 with values from `INT_MIN` to `INT_MAX`.

**c3** (`unsigned c3(unsigned)`). *Saw:* a loop that runs while the value is not zero: shift the result left, `and` the value with 1, `or`, shift the value right. *Concluded:* the bits of `x` reversed within its own length (for `x = 6 = 0b110` the result is `0b011 = 3`); not a 32-bit bit reversal, since the loop stops when `x` is zero. *Checked:* equal on 2^26 pseudo-random values and the edges `0`, `1`, `0x80000000`, `0xffffffff`.
