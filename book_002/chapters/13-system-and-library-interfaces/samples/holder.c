/* holder.c - holds a file open and a file mapped, then waits for a signal: a live process to look at through /proc. */
#include <fcntl.h>
#include <stdio.h>
#include <sys/mman.h>
#include <unistd.h>

int main(int argc, char **argv) {
    int fd = open(argc > 1 ? argv[1] : "/etc/hostname", O_RDONLY);
    void *m = mmap(NULL, 4096, PROT_READ, MAP_PRIVATE, fd, 0);
    int fd2 = open("/dev/null", O_WRONLY);
    (void)m; (void)fd2;
    puts("holding");
    fflush(stdout);
    pause();
    return 0;
}
