/* A C program that uses the Zig library. This is a genuine use of C in this book: it shows the C ABI from the C side. */
#include <stdio.h>
#include <string.h>

int zig_add(int a, int b);
unsigned int zig_crc32(const unsigned char *data, unsigned long len);

int main(void) {
    const char *s = "123456789";
    printf("zig_add(2, 3) = %d\n", zig_add(2, 3));
    printf("zig_crc32(\"%s\") = 0x%X\n", s, zig_crc32((const unsigned char *)s, strlen(s)));
    return 0;
}
