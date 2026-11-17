/* plat.h - the platform layer of wcount (Chapter 22): everything the program needs from the operating system. */
#ifndef PLAT_H
#define PLAT_H
#include <stddef.h>

/* read the whole file into buf (at most cap bytes); returns the number of bytes, or -1 if the file cannot be opened or read */
long plat_read_file(const char *path, char *buf, size_t cap);
/* the name of the platform, for the report line */
const char *plat_name(void);
/* make standard output write bytes exactly as given (a no-op where that is already so) */
void plat_binary_stdout(void);
#endif
