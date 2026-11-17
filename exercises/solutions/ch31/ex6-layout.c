#include <stdint.h>
#include <stddef.h>
#include <stdio.h>
struct S { uint8_t a; uint16_t b; uint8_t c; uint32_t d; uint8_t e; };
int main(void) { printf("C size %zu\n", sizeof(struct S)); return 0; }
