// Chapter 16: the same job on an array of structures and on a structure of arrays, in C (the compiler's choice of loop).
// Total xp of N characters, R passes. Build: gcc -O2 ch16_soa.c   (the book also compiles it with -O0)
#include <stdio.h>
#include <stdint.h>
#include <stdlib.h>
#include <time.h>
#define N 1000000
#define R 50
struct character { uint32_t xp; uint16_t hp_max, hp_cur; uint8_t name_len; char name[32]; uint8_t class_id, level, scores[6]; };
static double now(void) { struct timespec t; clock_gettime(CLOCK_MONOTONIC, &t); return t.tv_sec * 1000.0 + t.tv_nsec / 1e6; }
int main(void) {
    struct character *aos = calloc(N, sizeof *aos);
    uint32_t *xp = calloc(N, 4);
    for (uint32_t i = 0; i < N; i++) { aos[i].xp = xp[i] = i & 1023; }
    printf("C: sizeof(struct character) = %zu\n", sizeof(struct character));
    uint32_t sum = 0;
    double t0 = now();
    for (int p = 0; p < R; p++) { __asm__ volatile("" ::: "memory"); sum = 0; for (uint32_t i = 0; i < N; i++) sum += aos[i].xp; }
    double t1 = now();
    printf("C: array of structures, total xp %u: %.0f ms\n", sum, t1 - t0);
    t0 = now();
    for (int p = 0; p < R; p++) { __asm__ volatile("" ::: "memory"); sum = 0; for (uint32_t i = 0; i < N; i++) sum += xp[i]; }
    t1 = now();
    printf("C: structure of arrays, total xp %u: %.0f ms\n", sum, t1 - t0);
    return 0;
}
