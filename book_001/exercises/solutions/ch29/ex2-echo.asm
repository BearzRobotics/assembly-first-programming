; Exercise 2 (Chapter 29): send back every byte that arrives on the serial port.
; The receiver sets RXC0 in UCSR0A when a byte is waiting in UDR0; reading UDR0 takes it out and clears the flag.
.include "avr.inc"

.text
.globl __vectors
__vectors:
    jmp   reset

reset:
    ldi   r16, lo8(RAMEND)
    out   SP_L, r16
    ldi   r16, hi8(RAMEND)
    out   SP_H, r16
    ldi   r16, 0
    sts   UBRR0H, r16
    ldi   r16, BAUD_UBRR
    sts   UBRR0L, r16
    ldi   r16, (1<<RXEN0)|(1<<TXEN0) ; both directions
    sts   UCSR0B, r16
    ldi   r16, (1<<UCSZ01)|(1<<UCSZ00)
    sts   UCSR0C, r16
echo:
    lds   r17, UCSR0A
    sbrs  r17, RXC0                 ; a byte waiting?
    rjmp  echo
    lds   r18, UDR0                 ; take it
send:
    lds   r17, UCSR0A
    sbrs  r17, UDRE0                ; wait for room to send
    rjmp  send
    sts   UDR0, r18
    rjmp  echo
