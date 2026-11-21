/* recovered_challenge.h - the solution of Chapter 11's independent challenge (see challenge-answer.md for the evidence). */
#include <stddef.h>

struct big;                                                           /* 24 bytes: written through the hidden pointer */
struct pair;

void         *make_big(void *result, int n);                          /* ABI level of: struct big make_big(int n) */
int           logf_like(const char *fmt, ...);
float         half(float x);
int           clamp(int v, int lo, int hi);
unsigned char checksum8(const unsigned char *p, size_t n);
void          swap_pair(struct pair *p);
