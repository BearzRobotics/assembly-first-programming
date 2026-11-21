/* ex5-call7.c - Chapter 7, exercise 5: a call with seven integer arguments for the Microsoft x64 convention.
 * clang --target=x86_64-pc-windows-msvc -O2 -c ex5-call7.c */
extern int f7(int, int, int, int, int, int, int);
int call7(void) { return f7(1, 2, 3, 4, 5, 6, 7); }
