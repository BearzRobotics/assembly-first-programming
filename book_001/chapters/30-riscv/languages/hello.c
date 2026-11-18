/* hello.c - the greeting of hello.S, in C, for QEMU's RISC-V "virt" machine (no operating system, no C library).
   clang --target=riscv64 -march=rv64im -mabi=lp64 -mcmodel=medany -O1 -ffreestanding -nostdlib -fuse-ld=lld -Wl,-T,../virt.ld -o hello_c.elf hello.c */
#define UART   ((volatile unsigned char *)0x10000000)
#define FINISH ((volatile unsigned int *)0x100000)

static void put_char(char c) {
    while (!(UART[5] & 0x20)) { }          /* line status: transmitter holding register empty */
    UART[0] = (unsigned char)c;
}

void main(void) {
    for (const char *p = "Hello from C on RISC-V!\n"; *p; p++) put_char(*p);
    *FINISH = 0x5555;
    for (;;) { }
}

/* The start-up code C assumes the system provides: set the stack pointer, then call main. */
__attribute__((naked, section(".text.start"))) void _start(void) {
    __asm__ volatile("la sp, __stack_top\n\tcall main");
}
