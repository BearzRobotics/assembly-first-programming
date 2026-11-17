# Documentation exercise: the baud-rate register

**Where:** the ATmega328P data sheet (cached: `reference/manuals/vendor/atmega328p-datasheet.pdf`), chapter "USART0", section "Baud rate generator", table "Equations for calculating baud rate register setting". For the asynchronous normal mode the register value is

    UBRRn = fOSC / (16 * BAUD) - 1      and the baud rate you actually get is   BAUD = fOSC / (16 * (UBRRn + 1))

(the data sheet's own example macro is `#define MYUBRR FOSC/16/BAUD-1`). With the Uno's 16 MHz crystal: 9600 baud gives 103.17, so `UBRR0 = 103` and the real rate is 9615.4 baud (0.16% fast); `UBRR0 = 51` gives 19231 baud.

**Experiment:** `doc_baud.zig` sends `0123456789` + newline (11 characters) with `UBRR0 = 103` (`doc_baud_103.elf`) and with `UBRR0 = 51` (`doc_baud_51.elf`), under simavr (simulated time, so the timings do not depend on this machine):

    UBRR0 = 103:  tx "0123456789" at 11.456 ms
    UBRR0 =  51:  tx "0123456789" at  5.734 ms

The ratio is 1.998: halving the register value (about) doubles the speed, as the formula says. (11 characters of 10 bits at 9615 baud is 11.44 ms: the stamp is the moment the line is complete.)
