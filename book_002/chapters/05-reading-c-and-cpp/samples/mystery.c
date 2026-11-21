/* mystery.c - the independent challenge of Chapter 5. You get it stripped (out/mystery); this source is the answer key. */
#include <stdint.h>
#include <stdio.h>

typedef struct {
    int32_t w;
    int32_t h;
    const uint8_t *px;
} img_t;

#define NOINLINE __attribute__((noinline))

NOINLINE unsigned long hash(const uint8_t *p, unsigned long n)
{
    unsigned long h = 5381;
    for (unsigned long i = 0; i < n; i++)
        h = (h * 33) ^ p[i];
    return h;
}

NOINLINE int bright(const img_t *im)
{
    long sum = 0;
    int n = im->w * im->h;
    for (int i = 0; i < n; i++)
        sum += im->px[i];
    return (int)(sum / n);
}

NOINLINE int sat_add(int a, int b)
{
    long r = (long)a + b;
    if (r > 255)
        return 255;
    if (r < 0)
        return 0;
    return (int)r;
}

int main(void)
{
    static const uint8_t px[4] = {10, 20, 30, 40};
    img_t im = {2, 2, px};
    printf("%lu\n", hash((const uint8_t *)"reverse", 7));
    printf("%d\n", bright(&im));
    printf("%d %d %d\n", sat_add(250, 10), sat_add(-5, 3), sat_add(100, 20));
    return 0;
}
