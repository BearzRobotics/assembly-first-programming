#include <stdio.h>
#include <stdlib.h>
int main(void) { srand(12345); printf("C srand/rand: "); for (int i = 0; i < 3; i++) printf("%d ", rand() % 6 + 1); puts("(note: rand() % 6, the biased method of Chapter 11)"); return 0; }
