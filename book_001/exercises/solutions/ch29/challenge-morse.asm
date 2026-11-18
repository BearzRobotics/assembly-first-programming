; Independent challenge (Chapter 29): send SOS in Morse code on the LED.  One unit = 100 ms: a dot is 1 unit on, a dash 3
; units on, 1 unit off between the parts of a letter, 3 units off between letters.  Timing comes from the 1 ms interrupt of
; reaction.asm (Timer 1); the pattern is a table of durations in FLASH, alternating on, off, on, off, ... starting with on.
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
    push  r16
    in    r16, SREG
    push  r16
    push  r24
    push  r25
    lds   r24, ms
    lds   r25, ms+1
    adiw  r24, 1
    sts   ms, r24
    sts   ms+1, r25
    pop   r25
    pop   r24
    pop   r16
    out   SREG, r16
    pop   r16
    reti

ms_now:                             ; -> r25:r24, atomic
    in    r18, SREG
    cli
    lds   r24, ms
    lds   r25, ms+1
    out   SREG, r18
    ret

; wait_units(r22): wait r22 * 100 ms, measured from the end of the previous wait so that errors do not add up.
; r13:r12 holds the time the current step is due to end (it advances by 100 ms for every unit).
wait_units:
1:  ldi   r24, lo8(100)
    ldi   r25, hi8(100)
    add   r12, r24
    adc   r13, r25
2:  rcall ms_now
    cp    r24, r12
    cpc   r25, r13
    brne  2b                        ; (the counter moves one step at a time, so it cannot jump over the due time)
    dec   r22
    brne  1b
    ret

reset:
    ldi   r16, lo8(RAMEND)
    out   SP_L, r16
    ldi   r16, hi8(RAMEND)
    out   SP_H, r16
    sbi   DDRB, LED
    ldi   r16, 0
    sts   TCCR1A, r16
    ldi   r16, hi8(249)
    sts   OCR1AH, r16
    ldi   r16, lo8(249)
    sts   OCR1AL, r16
    ldi   r16, (1<<OCIE1A)
    sts   TIMSK1, r16
    ldi   r16, (1<<WGM12)|(1<<CS11)|(1<<CS10)
    sts   TCCR1B, r16
    sei
    rcall ms_now
    movw  r12, r24                  ; the start of the pattern
    ldi   r30, lo8(pattern)
    ldi   r31, hi8(pattern)
    ldi   r20, 17                   ; 17 steps, alternating on and off, starting with on
    sbi   PORTB, LED
step:
    lpm   r22, Z+
    rcall wait_units
    sbi   PINB, LED                 ; toggle
    dec   r20
    brne  step
    cbi   PORTB, LED                ; after the 17th step the LED is on: the pattern ends with it off
    cli
    sleep

; S = ... (three dots), O = --- (three dashes), S = ...
;          S                      O                      S
pattern: .byte 1,1,1,1,1,  3,   3,1,3,1,3,  3,   1,1,1,1,1
         .balign 2

.section .bss
ms: .space 2
