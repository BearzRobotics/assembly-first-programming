/* avr_fw.c - the firmware of the "ACME" sensor node's small AVR (an ATmega328P at 16 MHz). Written for this book.
   It prints a banner at 9600 baud, answers  v  with its version, ?  with a service code, and adds one to every other byte it receives. */
#include <avr/io.h>
#include <avr/pgmspace.h>

static const char banner[] PROGMEM = "ACME-AVR v1.3 ready\r\n";
static const char service[] PROGMEM = "service-code=4711\r\n";
static const char version[] PROGMEM = "1.3\r\n";

static void tx(char c) { while (!(UCSR0A & (1 << UDRE0))) ; UDR0 = c; }
static char rx(void)   { while (!(UCSR0A & (1 << RXC0))) ; return UDR0; }
static void puts_p(const char *p) { char c; while ((c = pgm_read_byte(p++))) tx(c); }

int main(void) {
    UBRR0 = 103;                              /* 16 MHz / (16 * 9600) - 1 = 103.17 */
    UCSR0B = (1 << TXEN0) | (1 << RXEN0);
    puts_p(banner);
    for (;;) {
        char c = rx();
        if (c == '?') puts_p(service);
        else if (c == 'v') puts_p(version);
        else tx(c + 1);
    }
}
