; Documentation exercise 2 (Chapter 29): which clock-select bits of TCCR1B give which prescaler?  Assemble with --defsym CSBITS=n
; (n = 1..5, the value of CS12:CS10) and --defsym PERIOD=9999; the program waits for the compare-match flag OCF1A by polling
; (no interrupts), clears it by writing 1 to it, and toggles the LED, so the LED edges are one timer period apart.
.include "avr.inc"

.text
.globl __vectors
__vectors:
    jmp   reset

reset:
    sbi   DDRB, LED
    ldi   r16, 0
    sts   TCCR1A, r16
    ldi   r16, hi8(PERIOD)
    sts   OCR1AH, r16
    ldi   r16, lo8(PERIOD)
    sts   OCR1AL, r16
    ldi   r16, (1<<WGM12) | CSBITS  ; CTC mode, and the clock select under test
    sts   TCCR1B, r16
loop:
    sbis  TIFR1, OCF1A              ; wait for the compare-match flag
    rjmp  loop
    sbi   TIFR1, OCF1A              ; clear it: a flag is cleared by writing a 1 to it
    sbi   PINB, LED                 ; toggle the LED
    rjmp  loop
