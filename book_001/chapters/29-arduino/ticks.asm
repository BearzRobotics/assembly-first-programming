; ticks.asm - Timer 1 interrupts every 100 ms; the interrupt routine only counts. The main program waits for the count to
; change and sends one character per tick: ten dots, then a newline, then it stops.
; A program whose only output is serial can be run in QEMU as well as in simavr (QEMU's Arduino machine has no way to
; press a button or watch a pin, but its timers and its serial port work).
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
    vector 11, timer1_compa         ; TIMER1 COMPA
    .rept 14
    vector (. - __vectors) / 4, unexpected
    .endr
unexpected:
    jmp   reset

timer1_compa:                       ; ticks = ticks + 1; saves what it changes
    push  r16
    in    r16, SREG
    push  r16
    lds   r16, ticks
    inc   r16
    sts   ticks, r16
    pop   r16
    out   SREG, r16
    pop   r16
    reti

reset:
    ldi   r16, lo8(RAMEND)
    out   SP_L, r16
    ldi   r16, hi8(RAMEND)
    out   SP_H, r16
    ldi   r16, 0
    sts   UBRR0H, r16
    ldi   r16, BAUD_UBRR
    sts   UBRR0L, r16
    ldi   r16, (1<<TXEN0)
    sts   UCSR0B, r16
    ldi   r16, (1<<UCSZ01)|(1<<UCSZ00)
    sts   UCSR0C, r16
    ldi   r16, 0                    ; Timer 1, CTC mode, clk/256 = 62,500 Hz, TOP = 6249: a match every 100 ms
    sts   TCCR1A, r16
    ldi   r16, hi8(6249)
    sts   OCR1AH, r16
    ldi   r16, lo8(6249)
    sts   OCR1AL, r16
    ldi   r16, (1<<OCIE1A)
    sts   TIMSK1, r16
    ldi   r16, (1<<WGM12)|(1<<CS12)
    sts   TCCR1B, r16
    sei
    clr   r17                       ; r17 = the tick count we have already reported
loop:
    lds   r16, ticks
    cp    r16, r17
    breq  loop                      ; nothing new
    inc   r17
    ldi   r18, '.'
    rcall putc
    cpi   r17, 10
    brne  loop
    ldi   r18, '\r'
    rcall putc
    ldi   r18, '\n'
    rcall putc
    cli
    sleep
    rjmp  loop

putc:
    lds   r19, UCSR0A
    sbrs  r19, UDRE0
    rjmp  putc
    sts   UDR0, r18
    ret

.section .bss
ticks: .space 1
