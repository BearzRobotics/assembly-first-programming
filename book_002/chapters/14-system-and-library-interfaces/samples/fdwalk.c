/* fdwalk.c - opens, duplicates and closes descriptors, then lists its own /proc/self/fd, so that a reconstruction of the
   descriptor table from a system-call trace can be compared with the real table. */
#include <dirent.h>
#include <fcntl.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/socket.h>
#include <unistd.h>

int main(void) {
    int a = open("/etc/hostname", O_RDONLY);          /* a regular file                       */
    int b = open("/dev/null", O_WRONLY);              /* a device                             */
    int c = dup(a);                                   /* a second name for the same file      */
    int p[2];
    pipe(p);                                          /* two descriptors, a pipe              */
    int sv[2];
    socketpair(AF_UNIX, SOCK_STREAM, 0, sv);          /* two connected sockets                */
    dup2(b, 12);                                      /* a descriptor at a chosen number      */
    close(a);                                         /* closed: its number (3) is free again ...        */
    close(p[1]);
    int d = open("/etc/passwd", O_RDONLY | O_CLOEXEC); /* ... the LOWEST free number: 3 */
    (void)c; (void)d;
    DIR *dir = opendir("/proc/self/fd");
    int dfd = dirfd(dir);
    struct dirent *e;
    printf("open at the end:");
    while ((e = readdir(dir)))
        if (e->d_name[0] != '.' && atoi(e->d_name) != dfd) {
            printf(" %s", e->d_name);
        }
    printf("\n");
    closedir(dir);
    return 0;
}
