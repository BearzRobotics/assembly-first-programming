/* panic_c.c - the C answer to "the program gave up": abort() raises SIGABRT. */
#include <stdlib.h>

int main(void)
{
    abort();
}
