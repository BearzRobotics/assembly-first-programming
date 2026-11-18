/* ms_tick.c - the millisecond counter of reaction.asm, written in C for avr-gcc.
 *   avr-gcc -mmcu=atmega328p -Os -S -o ms_tick.s ms_tick.c      (Chapter 29, section 29.10)
 * The tick is "Timer 1 compare match A every 1 ms"; ms_now() reads the 16-bit counter with interrupts off. */
#include <avr/io.h>
#include <avr/interrupt.h>

static volatile unsigned int ms;

ISR(TIMER1_COMPA_vect) {            /* the compiler places this in vector 11 and writes the register saves for us */
    ms++;
}

unsigned int ms_now(void) {
    unsigned char sreg = SREG;      /* remember whether interrupts were on */
    cli();
    unsigned int t = ms;
    SREG = sreg;
    return t;
}

void timer_init(void) {
    OCR1A = 249;                    /* 16 MHz / 64 / (249 + 1) = 1000 Hz */
    TIMSK1 = 1 << OCIE1A;
    TCCR1B = (1 << WGM12) | (1 << CS11) | (1 << CS10);
}
