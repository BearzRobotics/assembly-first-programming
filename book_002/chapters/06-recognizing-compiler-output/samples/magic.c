/* magic.c - checks, for EVERY 32-bit value, that the instruction sequences the compiler chose for x/10, x/100 and x%8 compute
 * what the C operators compute. Each function is the sequence from the listing of the chapter, written out step by step. */
#include <stdint.h>
#include <stdio.h>

static uint32_t div10_gcc(uint32_t x)            /* mov eax,edi; mov edx,0xcccccccd; imul rax,rdx; shr rax,0x23 */
{
    uint64_t rax = x;
    rax *= 0xcccccccdu;
    return (uint32_t)(rax >> 35);
}

static int32_t div100_gcc(int32_t x)             /* movsxd rax,edi; sar edi,0x1f; imul rax,rax,0x51eb851f; sar rax,0x25; sub eax,edi */
{
    int64_t rax = x;
    int32_t edi = x >> 31;
    rax *= 0x51eb851f;
    rax >>= 37;
    return (int32_t)rax - edi;
}

static int32_t mod8_gcc(int32_t x)               /* mov edx,edi; sar edx,0x1f; shr edx,0x1d; lea eax,[rdi+rdx]; and eax,7; sub eax,edx */
{
    uint32_t edx = (uint32_t)(x >> 31);
    edx >>= 29;
    uint32_t eax = ((uint32_t)x + edx) & 7;
    return (int32_t)(eax - edx);
}

int main(void)
{
    uint64_t bad10 = 0, bad100 = 0, bad8 = 0;
    for (uint64_t i = 0; i <= 0xffffffffu; i++) {
        uint32_t u = (uint32_t)i;
        int32_t s = (int32_t)u;
        bad10 += div10_gcc(u) != u / 10;
        bad100 += div100_gcc(s) != s / 100;
        bad8 += mod8_gcc(s) != s % 8;
    }
    printf("x / 10  (unsigned): %llu of 4294967296 values differ\n", (unsigned long long)bad10);
    printf("x / 100 (signed):   %llu of 4294967296 values differ\n", (unsigned long long)bad100);
    printf("x %% 8   (signed):   %llu of 4294967296 values differ\n", (unsigned long long)bad8);
    return (bad10 | bad100 | bad8) != 0;
}
