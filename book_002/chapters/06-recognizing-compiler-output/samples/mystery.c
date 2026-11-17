/* mystery.c - exercise 1 of Chapter 6. Four functions with uninformative names; the reader reads their machine code (show.py) and
 * writes the C. This file is the answer key. */
int m1(int x) { return x / 16; }
int m2(int x) { return (x * 5) & 0xff; }
int m3(int x) { return x < 0 ? -x : x; }
int m4(unsigned x) { return x != 0 && (x & (x - 1)) == 0; }
