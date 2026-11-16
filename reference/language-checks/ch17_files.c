// Chapter 17: C's stdio sits on top of open/read/write/close. fread of ONE byte at a time still makes few read calls.
#include <stdio.h>
#include <errno.h>
#include <string.h>
int main(void) {
    char name[] = "/tmp/ch17_c.txt";
    FILE *f = fopen(name, "w");
    for (int i = 0; i < 10000; i++) fputc('a' + i % 26, f);
    if (fclose(f) != 0) perror("fclose");
    f = fopen(name, "r");
    long n = 0; int c;
    while ((c = fgetc(f)) != EOF) n++;
    fclose(f);
    printf("C: read back %ld bytes one fgetc at a time\n", n);
    FILE *g = fopen("/no/such/file", "r");
    printf("C: fopen(\"/no/such/file\") = %p, errno = %d (%s)\n", (void *)g, errno, strerror(errno));
    return 0;
}
