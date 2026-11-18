/* simrun.c - run an ATmega328P firmware in simavr (libsimavr) with a scripted outside world.
 *
 *   simrun FIRMWARE.elf [options]
 *     --mhz N              clock in MHz (default 16, the Uno's crystal)
 *     --max TIME           stop after this much simulated time (default 5s)
 *     --led PIN            watch an output pin and print every change      (default B5, Uno pin 13)
 *     --button PIN         the pin a push-button pulls to ground            (default D2, Uno pin 2)
 *     --press TIME [LEN]   press the button at TIME (hold LEN, default 50ms)
 *     --send TIME TEXT     put the bytes of TEXT into the serial receiver (UART0 RX) at TIME
 *     --dump ADDR LEN      at the end, print LEN bytes of data space from ADDR (hex or decimal)
 *     --regs               at the end, print r0..r31 and SREG
 *   TIME is a number with a unit: 250us, 12ms, 1.5s.   PIN is a port letter and a bit: B5, D2.
 *
 * It prints one line per event, in simulated time (never wall-clock time), so a run is repeatable:
 *     [   1000.000 ms] LED B5 on
 *     [    712.500 ms] tx "Reaction: 234 ms"        (a line of serial output, when its newline is sent)
 *     tx (no newline yet) "RRRR"                    (at the end: output that never got a newline)
 *     end: sleeping after 123456 cycles
 * The firmware ends a run by executing "cli" and then "sleep": simavr stops when the processor sleeps with
 * interrupts disabled.  A firmware that never does is stopped by --max.
 */
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <ctype.h>
#include <fcntl.h>
#include <unistd.h>
#include "sim_avr.h"
#include "sim_elf.h"
#include "sim_io.h"
#include "avr_ioport.h"
#include "avr_uart.h"

#define MAXEV 256
typedef struct { uint64_t cycle; int kind; int arg; } event_t;   /* kind: 0 button level, 1 serial byte */
static event_t ev[MAXEV]; static int nev, next_ev;
static avr_t *avr;
static double mhz = 16;
static char led_port = 'B'; static int led_bit = 5;
static char btn_port = 'D'; static int btn_bit = 2;
static char line[512]; static int linelen;

static void stamp(void) {
    uint64_t us1000 = (uint64_t)((double)avr->cycle * 1000.0 / mhz);          /* nanoseconds */
    printf("[%8llu.%03llu ms] ", (unsigned long long)(us1000 / 1000000), (unsigned long long)((us1000 / 1000) % 1000));
}
static void led_changed(struct avr_irq_t *irq, uint32_t value, void *param) {
    (void)irq; (void)param; stamp(); printf("LED %c%d %s\n", led_port, led_bit, value ? "on" : "off");
}
static void uart_tx(struct avr_irq_t *irq, uint32_t value, void *param) {
    (void)irq; (void)param;
    if (value == '\n') { stamp(); printf("tx \"%s\"\n", line); linelen = 0; line[0] = 0; return; }
    if (value == '\r') return;
    if (linelen < (int)sizeof line - 1) { line[linelen++] = (value >= 32 && value < 127) ? (char)value : '?'; line[linelen] = 0; }
}
static double parse_time(const char *s) {
    char *e; double v = strtod(s, &e);
    if (!strcmp(e, "us")) return v;
    if (!strcmp(e, "ms")) return v * 1e3;
    if (!strcmp(e, "s")) return v * 1e6;
    fprintf(stderr, "simrun: time needs a unit (us, ms, s): %s\n", s); exit(2);
}
static uint64_t us_to_cycles(double us) { return (uint64_t)(us * mhz + 0.5); }
static void add_event(double us, int kind, int arg) {
    if (nev >= MAXEV) { fprintf(stderr, "simrun: too many events\n"); exit(2); }
    ev[nev++] = (event_t){ us_to_cycles(us), kind, arg };
}
static int cmp_ev(const void *a, const void *b) {
    const event_t *x = a, *y = b; return x->cycle < y->cycle ? -1 : x->cycle > y->cycle; }
static void parse_pin(const char *s, char *port, int *bit) {
    if (strlen(s) != 2 || !isupper((unsigned char)s[0]) || s[1] < '0' || s[1] > '7') { fprintf(stderr, "simrun: pin like B5: %s\n", s); exit(2); }
    *port = s[0]; *bit = s[1] - '0';
}

int main(int argc, char **argv) {
    if (argc < 2) { fprintf(stderr, "usage: simrun FIRMWARE.elf [options]  (see the top of simrun.c)\n"); return 2; }
    const char *fw = argv[1]; double max_us = 5e6; int regs = 0; unsigned dump_addr = 0, dump_len = 0;
    for (int i = 2; i < argc; i++) {
        if (!strcmp(argv[i], "--mhz") && i + 1 < argc) mhz = atof(argv[++i]);
        else if (!strcmp(argv[i], "--max") && i + 1 < argc) max_us = parse_time(argv[++i]);
        else if (!strcmp(argv[i], "--led") && i + 1 < argc) parse_pin(argv[++i], &led_port, &led_bit);
        else if (!strcmp(argv[i], "--button") && i + 1 < argc) parse_pin(argv[++i], &btn_port, &btn_bit);
        else if (!strcmp(argv[i], "--press") && i + 1 < argc) {
            double t = parse_time(argv[++i]), len = 50e3;
            if (i + 1 < argc && isdigit((unsigned char)argv[i + 1][0])) len = parse_time(argv[++i]);
            add_event(t, 0, 0); add_event(t + len, 0, 1);
        }
        else if (!strcmp(argv[i], "--send") && i + 2 < argc) {
            double t = parse_time(argv[++i]); const char *txt = argv[++i];
            for (int k = 0; txt[k]; k++) add_event(t + k * 1042.0, 1, (unsigned char)txt[k]);   /* one byte per 10 bits at 9600 baud */
        }
        else if (!strcmp(argv[i], "--dump") && i + 2 < argc) { dump_addr = (unsigned)strtoul(argv[++i], 0, 0); dump_len = (unsigned)strtoul(argv[++i], 0, 0); }
        else if (!strcmp(argv[i], "--regs")) regs = 1;
        else { fprintf(stderr, "simrun: unknown option %s\n", argv[i]); return 2; }
    }
    elf_firmware_t f; memset(&f, 0, sizeof f);
    fflush(stdout); fflush(stderr);                      /* simavr prints "Loaded N .text ..." while loading: hide it */
    int saved = dup(1), saved2 = dup(2), null = open("/dev/null", O_WRONLY); dup2(null, 1); dup2(null, 2); close(null);
    int bad = elf_read_firmware(fw, &f);
    fflush(stdout); fflush(stderr); dup2(saved, 1); dup2(saved2, 2); close(saved); close(saved2);
    if (bad) { fprintf(stderr, "simrun: cannot read %s\n", fw); return 1; }
    strcpy(f.mmcu, "atmega328p"); f.frequency = (uint32_t)(mhz * 1e6);
    avr = avr_make_mcu_by_name(f.mmcu);
    if (!avr) { fprintf(stderr, "simrun: unknown mcu\n"); return 1; }
    avr_init(avr); avr->log = 0;                       /* 0 = silent: simavr's own messages are not part of the output */
    avr_load_firmware(avr, &f);
    uint32_t flags = 0;                                 /* no simavr console: we print the serial lines ourselves */
    avr_ioctl(avr, AVR_IOCTL_UART_SET_FLAGS('0'), &flags);
    avr_irq_register_notify(avr_io_getirq(avr, AVR_IOCTL_UART_GETIRQ('0'), UART_IRQ_OUTPUT), uart_tx, NULL);
    avr_irq_t *led = avr_io_getirq(avr, AVR_IOCTL_IOPORT_GETIRQ(led_port), IOPORT_IRQ_PIN0 + led_bit);
    avr_irq_register_notify(led, led_changed, NULL);
    avr_irq_t *btn = avr_io_getirq(avr, AVR_IOCTL_IOPORT_GETIRQ(btn_port), IOPORT_IRQ_PIN0 + btn_bit);
    if (!(led_port == btn_port && led_bit == btn_bit)) avr_raise_irq(btn, 1);   /* the button is released: the pull-up makes it 1 */
    avr_irq_t *rx = avr_io_getirq(avr, AVR_IOCTL_UART_GETIRQ('0'), UART_IRQ_INPUT);
    qsort(ev, nev, sizeof ev[0], cmp_ev);
    uint64_t end = us_to_cycles(max_us); const char *why = "max time";
    while (avr->cycle < end) {
        while (next_ev < nev && ev[next_ev].cycle <= avr->cycle) {
            event_t *e = &ev[next_ev++];
            if (e->kind == 0) { stamp(); printf("button %c%d %s\n", btn_port, btn_bit, e->arg ? "released" : "pressed"); avr_raise_irq(btn, e->arg ? 1 : 0); }
            else avr_raise_irq(rx, (uint32_t)e->arg);
        }
        int st = avr_run(avr);
        if (st == cpu_Done || st == cpu_Crashed) { why = st == cpu_Done ? "sleeping" : "crashed"; break; }
    }
    if (linelen) printf("tx (no newline yet) \"%s\"\n", line);   /* serial output that never got its newline: shown, not lost */
    printf("end: %s after %llu cycles\n", why, (unsigned long long)avr->cycle);
    if (dump_len) { printf("data %04x:", dump_addr); for (unsigned k = 0; k < dump_len; k++) printf(" %02x", avr->data[dump_addr + k]); printf("\n"); }
    if (regs) { for (int r = 0; r < 32; r++) printf("r%d=%02x%s", r, avr->data[r], r % 8 == 7 ? "\n" : " "); printf("SREG=%02x SP=%04x\n", avr->data[0x5F], avr->data[0x5D] | (avr->data[0x5E] << 8)); }
    return 0;
}
