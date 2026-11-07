/* mathlib.h: the C view of the functions in mathlib.asm. The compiler trusts these declarations completely:
   it cannot check them against the assembly. If they disagree with the code, nothing warns you. */
#ifndef MATHLIB_H
#define MATHLIB_H
#include <stddef.h>

struct min_max { long min; long max; };

long sum_ints(const int *values, size_t count);
int clamp(int x, int low, int high);
struct min_max min_max(const long *values, size_t count);
size_t count_above(const int *values, size_t count, int limit);

#endif
