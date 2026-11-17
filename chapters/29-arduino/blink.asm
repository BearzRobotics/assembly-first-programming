; blink.asm - the "L" LED on the Uno (PB5, pin 13) is on for half a second and off for half a second.
; No interrupts, no timer: the delay is a loop that counts cycles. Read the vector table first (reaction.asm shows all of it);
; here only entry 0 is used and the rest is never entered, so the code starts right behind it.
.include "avr.inc"

.text
.globl __vectors
__vectors:
    jmp   reset                     ; entry 0: the chip starts here after a reset

reset:
    sbi   DDRB, LED                 ; PB5 is an output (DDRB bit 5 = 1)
blink:
    sbi   PORTB, LED                ; LED on: set bit 5 of PORTB (one instruction, two cycles)
    rcall delay
    cbi   PORTB, LED                ; LED off
    rcall delay
    rjmp  blink

; delay(): about half a second at 16 MHz. A 24-bit counter in r26:r25:r24 counts down from 1,599,998 to 0.
; Each pass of the loop is subi (1 cycle) + sbci (1) + sbci (1) + brne (2 cycles when it jumps, 1 when it falls through).
; One pass = 5 cycles, the last one 4: the loop takes 5 * 1,599,998 - 1 cycles, and delay() 5 * 1,599,998 + 9 in all
; (rcall 3, three ldi 3, ret 4, plus the loop).  Exercise 4 asks you to check that number.
delay:
    ldi   r24, lo8(1599998)
    ldi   r25, hi8(1599998)
    ldi   r26, hlo8(1599998)
1:  subi  r24, 1
    sbci  r25, 0
    sbci  r26, 0
    brne  1b
    ret
