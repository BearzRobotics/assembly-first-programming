/* The same program in C, for comparison. */
#include <stdio.h>
#include <stdlib.h>
int main(void) { srand(42); for (int i = 0; i < 5; i++) printf("%d ", rand() % 6 + 1); printf("\n"); return 0; }
