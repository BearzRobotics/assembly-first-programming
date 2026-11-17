; Exercise 1 (Chapter 29): blink the LED with a Timer 1 interrupt instead of a delay loop.
; Timer 1 in CTC mode with clk/256 = 62,500 Hz and TOP = 31249 matches every (31249 + 1) / 62500 = 0.5 s. The interrupt routine
; toggles the LED; the main program has nothing to do. Build: see check_ch29.py (llvm-mc -I ../../../chapters/29-arduino ...).
.include "avr.inc"

.macro vector n, label
.if (. - __vectors) != (\n) * 4
    .error "vector \n is at the wrong address"
.endif
    jmp \label
.endm

.text
.globl __vectors
__vectors:
    vector 0, reset
    .rept 10
    vector (. - __vectors) / 4, unexpected
    .endr
    vector 11, timer1_compa
    .rept 14
    vector (. - __vectors) / 4, unexpected
    .endr
unexpected:
    jmp   reset

timer1_compa:
    sbi   PINB, LED                 ; writing a 1 to a PINx bit TOGGLES the PORTx bit (an ATmega feature; see the datasheet,
    reti                            ; "Toggling the Pin"): one instruction, no register used, so nothing needs saving

reset:
    ldi   r16, lo8(RAMEND)
    out   SP_L, r16
    ldi   r16, hi8(RAMEND)
    out   SP_H, r16
    sbi   DDRB, LED
    ldi   r16, 0
    sts   TCCR1A, r16
    ldi   r16, hi8(31249)
    sts   OCR1AH, r16
    ldi   r16, lo8(31249)
    sts   OCR1AL, r16
    ldi   r16, (1<<OCIE1A)
    sts   TIMSK1, r16
    ldi   r16, (1<<WGM12)|(1<<CS12) ; CS12 alone = clk/256
    sts   TCCR1B, r16
    sei
idle:
    rjmp  idle                      ; (a real program would sleep here to save power)
