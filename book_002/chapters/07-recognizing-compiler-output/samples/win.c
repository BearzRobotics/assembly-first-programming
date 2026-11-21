/* win.c - compiled by clang for the Microsoft x64 convention (no Windows headers needed): five arguments need shadow space. */
extern int f5(int, int, int, int, int);
int call5(void) { return f5(1, 2, 3, 4, 5); }
int add3(int a, int b, int c) { return a + b + c; }
