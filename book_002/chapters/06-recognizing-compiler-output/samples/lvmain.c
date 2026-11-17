/* lvmain.c - calls sum_to so that patterns.c can be linked into a program (section 6.12). */
extern int sum_to(int);
int main(int argc, char **argv) { (void)argv; return sum_to(argc + 9) & 0xff; }
int helper(int x) { return x * 2; }
