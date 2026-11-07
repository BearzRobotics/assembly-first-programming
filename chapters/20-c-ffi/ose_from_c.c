/* ose_from_c.c: a C program that uses the OSE library's assembly functions (io.asm and random.asm of Chapter 19).
   The library was written to the System V convention in Chapter 9, so C can call it with the right prototypes. */
#include <stdio.h>
#include <stdint.h>
#include <string.h>

/* parse_uint returns value in rax and status in edx: two integers, so it matches a 16-byte struct in rax:rdx. */
struct parsed { uint64_t value; uint64_t status; };

extern struct parsed parse_uint(const char *text, size_t length);
extern int64_t write_buf(const char *address, size_t length);
extern void rng_seed(uint64_t seed);
extern int roll_dice(int count, int sides);

int main(void) {
    const char *inputs[] = {"1234", "", "12x4", "4294967296", "4294967295"};
    for (size_t i = 0; i < sizeof inputs / sizeof inputs[0]; i++) {
        struct parsed p = parse_uint(inputs[i], strlen(inputs[i]));
        printf("parse_uint(\"%s\") = %llu, status %llu\n", inputs[i], (unsigned long long)p.value, (unsigned long long)p.status);
    }
    fflush(stdout);                       /* printf buffers; the assembly write_buf does not: flush first, to keep the order */
    write_buf("written by the assembly write_buf\n", 34);

    rng_seed(2024);
    int a = roll_dice(3, 6);
    rng_seed(2024);
    int b = roll_dice(3, 6);
    printf("3d6 twice from the same seed: %d and %d (%s)\n", a, b, a == b ? "same" : "different");
    int total = 0;
    for (int i = 0; i < 1000; i++) total += roll_dice(1, 6);
    printf("1000 d6 rolls average %.2f\n", total / 1000.0);
    return 0;
}
