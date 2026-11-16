/* boot.c: the hello boot sector, in C. */
static void put_char(char c) {
    __asm__ volatile("int $0x10" : : "a"((unsigned short)(0x0E00 | (unsigned char)c)), "b"(0x0007));
}
__attribute__((section(".text.start"), noreturn)) void _start(void) {
    __asm__ volatile("cli; xor %%ax,%%ax; mov %%ax,%%ds; mov %%ax,%%es; mov %%ax,%%ss; mov $0x7c00,%%sp; sti" ::: "ax");
    for (const char *p = "Hello from C in real mode!\r\n"; *p; p++) put_char(*p);
    for (;;) __asm__ volatile("hlt");
}
__attribute__((section(".signature"))) const unsigned short sig = 0xAA55;
