/* plat_linux.c - wcount's platform layer for Linux: open, read and close are thin wrappers over system calls. */
#include <fcntl.h>
#include <unistd.h>
#include "plat.h"

long plat_read_file(const char *path, char *buf, size_t cap) {
    int fd = open(path, O_RDONLY);
    if (fd < 0) return -1;
    size_t got = 0;
    for (;;) {
        ssize_t n = read(fd, buf + got, cap - got);
        if (n < 0) { close(fd); return -1; }
        if (n == 0 || (got += (size_t)n) == cap) break;
    }
    close(fd);
    return (long)got;
}

const char *plat_name(void) { return "linux"; }
void plat_binary_stdout(void) {}
