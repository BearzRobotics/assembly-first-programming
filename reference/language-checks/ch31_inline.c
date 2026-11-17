/* Chapter 31: no C library, no startup code. _start is the entry point (Chapter 2); the system call is inline assembly. */
static long sys3(long n, long a, long b, long c) {
    long r;
    __asm__ volatile("syscall" : "=a"(r) : "a"(n), "D"(a), "S"(b), "d"(c) : "rcx", "r11", "memory");
    return r;
}
void _start(void) {
    static const char msg[] = "hello from C inline asm\n";
    sys3(1, 1, (long)msg, sizeof msg - 1);      /* write(1, msg, len) */
    sys3(60, 7, 0, 0);                          /* exit(7) */
    for (;;) {}
}
