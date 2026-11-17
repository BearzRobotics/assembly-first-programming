/* rv_boot.c - the boot loader of the ACME node's main processor (RISC-V, RV64IM, no operating system). Written for this book.
   QEMU's "virt" machine puts a 16550 serial port at 0x10000000 and a power-off device ("test finisher") at 0x100000.
   The firmware image is found at IMAGE (0x80100000). The loader checks the header and prints the table of sections. */
#define UART   ((volatile unsigned char *)0x10000000)
#define FINISH ((volatile unsigned int *)0x100000)
#define IMAGE  ((const unsigned char *)0x80100000)

static void putc_(char c) { *UART = c; }
static void puts_(const char *s) { while (*s) putc_(*s++); }
static void putdec(unsigned v) { char b[12]; int n = 0; do { b[n++] = '0' + v % 10; v /= 10; } while (v); while (n) putc_(b[--n]); }
static void puthex(unsigned v) { int on = 0; puts_("0x"); for (int s = 28; s >= 0; s -= 4) { int d = (v >> s) & 15; if (d || on || s <= 12) { putc_("0123456789abcdef"[d]); on = 1; } } }
static unsigned rd16(const unsigned char *p) { return p[0] | p[1] << 8; }
static unsigned rd32(const unsigned char *p) { return p[0] | p[1] << 8 | p[2] << 16 | (unsigned)p[3] << 24; }
static int same(const unsigned char *p, const char *s, int n) { for (int i = 0; i < n; i++) if (p[i] != (unsigned char)s[i]) return 0; return 1; }

void boot_main(void) {
    puts_("ACME-RV boot loader\n");
    if (!same(IMAGE, "ACMEFW1", 8)) { puts_("no image\n"); *FINISH = 0x3333; for (;;) ; }
    unsigned sum = 0;
    for (int i = 0; i < 28; i++) sum += IMAGE[i];
    if (sum != rd32(IMAGE + 28)) { puts_("bad header checksum\n"); *FINISH = 0x3333; for (;;) ; }
    puts_("image version "); putdec(rd16(IMAGE + 8)); putc_('.'); putdec(rd16(IMAGE + 10)); putc_('\n');
    unsigned table = rd32(IMAGE + 16), count = rd32(IMAGE + 20);
    for (unsigned i = 0; i < count; i++) {
        const unsigned char *e = IMAGE + table + 16 * i;
        puts_("  "); for (int k = 0; k < 8 && e[k]; k++) putc_(e[k]);
        puts_(" offset "); puthex(rd32(e + 8)); puts_(" length "); putdec(rd32(e + 12)); putc_('\n');
    }
    puts_("boot ok\n");
    *FINISH = 0x5555;
    for (;;) ;
}

__attribute__((naked, section(".text.start"))) void _start(void) {
    __asm__ volatile("li sp, 0x80080000\n call boot_main");
}
