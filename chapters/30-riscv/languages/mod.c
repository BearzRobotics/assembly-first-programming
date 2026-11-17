/* mod.c - the OSE modifier rule, compiled for two machines (make -C .. compare):
     clang --target=riscv64 -march=rv64im -O1 -S -o mod.rv64.s mod.c
     clang --target=x86_64  -O1 -S -masm=intel -o mod.x86_64.s mod.c        */
int modifier(int score) {
    if (score < 9) return -1;
    if (score < 13) return 0;
    return 1;
}

long mul_add(long a, long b, long c) {
    return a * b + c;
}
