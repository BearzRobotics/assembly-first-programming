/* ex2-sum9.c - Chapter 23, exercise 2: nine integer arguments. Compile for both targets with the Makefile's flags:
   clang --target=x86_64-linux-gnu -O1 -fno-asynchronous-unwind-tables -fcf-protection=none -c ex2-sum9.c
   clang --target=x86_64-pc-windows-msvc (same flags) */
#include <stdint.h>
int64_t sum9(int64_t a, int64_t b, int64_t c, int64_t d, int64_t e, int64_t f, int64_t g, int64_t h, int64_t i) {
    return a + b * 2 + c * 3 + d * 4 + e * 5 + f * 6 + g * 7 + h * 8 + i * 9;
}
