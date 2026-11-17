#include <stdio.h>
#include <stdint.h>
#include <stddef.h>
int zig_add(int, int);
uint64_t zig_sum(const uint32_t *, size_t);
int main(void) {
    uint32_t v[4] = {1, 2, 3, 4000000000u};
    printf("zig_add(2, 3) = %d\nzig_sum = %llu\n", zig_add(2, 3), (unsigned long long)zig_sum(v, 4));
    return 0;
}
