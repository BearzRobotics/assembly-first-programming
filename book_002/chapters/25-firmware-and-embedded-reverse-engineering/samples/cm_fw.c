/* cm_fw.c - firmware of the ACME node's third chip, a Cortex-M3 class microcontroller (ARM, Thumb-2). Written for this book.
   The chip is invented: its peripherals are at made-up addresses in the usual place for such chips (0x40000000 and up). It is built, never run
   here (no ARM emulator is installed on the machine that wrote this book).  It blinks a pin and checks a 4-byte key. */
#define GPIO_OUT  (*(volatile unsigned *)0x40010C0C)
#define GPIO_DIR  (*(volatile unsigned *)0x40010C00)
#define TIMER_CNT (*(volatile unsigned *)0x40000024)
#define KEY_ADDR  ((const unsigned char *)0x20000100)

static unsigned rotl(unsigned x, int n) { return (x << n) | (x >> (32 - n)); }

/* A made-up key check: rotate-and-add over four bytes, compare with a constant. */
int key_ok(const unsigned char *k) {
    unsigned h = 0x1505;
    for (int i = 0; i < 4; i++) h = rotl(h, 5) + k[i];
    return h == 0x507195e6u;
}

void reset_handler(void) {
    GPIO_DIR = 1 << 13;
    for (;;) {
        if (key_ok(KEY_ADDR)) GPIO_OUT ^= 1 << 13;
        while (TIMER_CNT & 0x8000) ;
    }
}
void default_handler(void) { for (;;) ; }

extern unsigned _stack_top;
__attribute__((section(".vectors"), used)) void (*const vectors[])(void) = {
    (void (*)(void))0x20005000, reset_handler, default_handler, default_handler,
};
