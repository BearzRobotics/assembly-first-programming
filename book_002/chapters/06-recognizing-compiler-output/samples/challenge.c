/* challenge.c - the independent challenge of Chapter 6: three functions to recover from the machine code at -O2 (gcc and clang).
 * This file is the answer key. */
unsigned c1(unsigned x) { x ^= x >> 16; x *= 0x45d9f3bu; x ^= x >> 16; return x; }
int c2(const int *a, int n) { int m = a[0]; for (int i = 1; i < n; i++) if (a[i] > m) m = a[i]; return m; }
unsigned c3(unsigned x) { unsigned r = 0; while (x) { r = (r << 1) | (x & 1); x >>= 1; } return r; }
