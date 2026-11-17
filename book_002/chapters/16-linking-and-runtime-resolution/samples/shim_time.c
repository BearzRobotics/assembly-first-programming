/* shim_time.c: a shared library that defines time(), so the loader finds it before the C library's. */
#include <time.h>

time_t time(time_t *out) {
    if (out) *out = 86400 * 365;
    return 86400 * 365;
}
