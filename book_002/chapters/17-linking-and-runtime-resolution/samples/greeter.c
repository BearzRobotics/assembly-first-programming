/* greeter.c: its behavior depends on the environment. The reader gets it stripped (exercise 3). */
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

int main(void) {
    const char *mode = getenv("GREET_MODE");
    const char *who  = getenv("GREET_NAME");
    if (!who) who = "world";
    if (mode && strcmp(mode, "loud") == 0)
        printf("HELLO, %s!\n", who);
    else if (mode && strcmp(mode, "quiet") == 0)
        printf("hello, %s\n", who);
    else
        printf("hello %s\n", who);
    return 0;
}
