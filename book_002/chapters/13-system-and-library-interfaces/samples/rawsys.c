/* rawsys.c - a program with NO C library: it asks the kernel for things with the syscall instruction itself.
   Built static, -nostdlib. Its disassembly has no "write" to read: only a number in eax before each syscall. */
static long sys3(long n, long a, long b, long c) {
    long r;
    __asm__ volatile("syscall" : "=a"(r) : "a"(n), "D"(a), "S"(b), "d"(c) : "rcx", "r11", "memory");
    return r;
}
static const char msg[] = "raw hello\n";
void _start(void) {
    sys3(39, 0, 0, 0);                 /* getpid  */
    sys3(1, 1, (long)msg, sizeof msg - 1); /* write(1, msg, 10) */
    sys3(2, (long)"/no/such/file", 0, 0);  /* open("/no/such/file", O_RDONLY) -> -ENOENT */
    sys3(60, 3, 0, 0);                 /* exit(3) */
    for (;;) {}
}
