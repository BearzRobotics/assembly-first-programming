/* canary.c: a function with a local array: the compiler adds a stack protector when asked (Appendix K). */
#include <string.h>
__attribute__((noinline)) int copy_len(const char *s) {
    char buf[16];
    strncpy(buf, s, sizeof buf);
    return (int)strlen(buf);
}
