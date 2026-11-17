; fixed.asm - the solution of the Chapter 29 broken program: the vector table is right again, and the assembler now checks it.
; reaction.asm - a reaction timer for the Arduino Uno R3 (ATmega328P, 16 MHz).
;
;   Wiring:  push-button between Uno pin 2 (PD2) and GND (the program turns on the pull-up);
;            the LED is the one on the board (the "L" LED, Uno pin 13 = PB5); serial 9600 8N1 over the USB cable.
;   Play:    press the button to start; wait; when the LED lights, press again as fast as you can.
;            The time is printed in milliseconds.  Pressing before the LED lights is "Too early!".
;
;   Timer 1 counts 1 ms ticks (Timer1 compare-match A interrupt); every other part polls.
.include "avr.inc"       ; from ../../../chapters/29-arduino

.macro vector n, label              ; entry number n of the interrupt vector table: a two-word jump (4 bytes)
.if (. - __vectors) != (\n) * 4     ; the assembler checks that the entry really is where the chip will look for it
    .error "vector \n is at the wrong address"
.endif
    jmp \label
.endm

.text
.globl __vectors
__vectors:                          ; the table sits at flash address 0: the chip starts at entry 0 after a reset
    vector  0, reset                ;  0 RESET
    vector  1, unexpected           ;  1 INT0
    vector  2, unexpected           ;  2 INT1
    vector  3, unexpected           ;  3 PCINT0
    vector  4, unexpected           ;  4 PCINT1
    vector  5, unexpected           ;  5 PCINT2
    vector  6, unexpected           ;  6 WDT
    vector  7, unexpected           ;  7 TIMER2 COMPA
    vector  8, unexpected           ;  8 TIMER2 COMPB
    vector  9, unexpected           ;  9 TIMER2 OVF
    vector 10, unexpected           ; 10 TIMER1 CAPT
    vector 11, timer1_compa         ; 11 TIMER1 COMPA   <- our 1 ms tick
    vector 12, unexpected           ; 12 TIMER1 COMPB
    vector 13, unexpected           ; 13 TIMER1 OVF
    vector 14, unexpected           ; 14 TIMER0 COMPA
    vector 15, unexpected           ; 15 TIMER0 COMPB
    vector 16, unexpected           ; 16 TIMER0 OVF
    vector 17, unexpected           ; 17 SPI STC
    vector 18, unexpected           ; 18 USART RX
    vector 19, unexpected           ; 19 USART UDRE
    vector 20, unexpected           ; 20 USART TX
    vector 21, unexpected           ; 21 ADC
    vector 22, unexpected           ; 22 EE READY
    vector 23, unexpected           ; 23 ANALOG COMP
    vector 24, unexpected           ; 24 TWI
    vector 25, unexpected           ; 25 SPM READY

unexpected:                         ; an interrupt nobody asked for: start again (what avr-libc's startup code does too)
    jmp   reset

; ---------------------------------------------------------------------------------------------------------------
; timer1_compa: runs every millisecond. Adds 1 to the 16-bit counter `ms`. It must leave every register, and the
; flags in SREG, as it found them: the interrupted code does not know it ran.
timer1_compa:
    push  r16
    in    r16, SREG                 ; the flags are changed by adiw below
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
    reti                            ; return AND set the I flag again (plain ret would leave interrupts off)

; ms_now() -> r25:r24 = milliseconds since reset (mod 65536).  Clobbers r18.
; The two bytes are read with interrupts off: otherwise the tick could carry from the low byte to the high byte
; between the two reads and the answer would be wrong by 256.
ms_now:
    in    r18, SREG
    cli
    lds   r24, ms
    lds   r25, ms+1
    out   SREG, r18                 ; interrupts back to what they were
    ret

; ---------------------------------------------------------------------------------------------------------------
; uart_init(): 9600 baud, 8 data bits, no parity, 1 stop bit.
uart_init:
    ldi   r16, 0
    sts   UBRR0H, r16
    ldi   r16, BAUD_UBRR
    sts   UBRR0L, r16
    ldi   r16, (1<<RXEN0)|(1<<TXEN0)
    sts   UCSR0B, r16
    ldi   r16, (1<<UCSZ01)|(1<<UCSZ00)
    sts   UCSR0C, r16
    ret

; uart_putc(r18): wait until the transmit buffer is empty, then send the byte in r18.
uart_putc:
    lds   r19, UCSR0A
    sbrs  r19, UDRE0                ; skip the next instruction when UDRE0 = 1
    rjmp  uart_putc
    sts   UDR0, r18
    ret

; uart_puts(Z): send the zero-terminated string stored in FLASH at byte address Z.  Clobbers r18, r19, Z.
uart_puts:
    lpm   r18, Z+                   ; lpm: load from program memory (flash), then Z = Z + 1
    tst   r18
    breq  1f
    rcall uart_putc
    rjmp  uart_puts
1:  ret

; print_u16(r25:r24): send the number in decimal, without leading zeros.  Clobbers r18-r24, Z.
print_u16:
    ldi   r30, lo8(powers)
    ldi   r31, hi8(powers)
    ldi   r23, 5                    ; five digits, from 10000 down to 1
    clr   r19                       ; r19 = 1 once a digit has been sent
next_digit:
    lpm   r20, Z+                   ; r21:r20 = the power of ten
    lpm   r21, Z+
    clr   r22                       ; r22 = this digit
1:  cp    r24, r20                  ; while (value >= power) { value -= power; digit++ }
    cpc   r25, r21
    brlo 2f
    sub   r24, r20
    sbc   r25, r21
    inc   r22
    rjmp  1b
2:  tst   r22
    brne  emit
    tst   r19
    brne  emit
    cpi   r23, 1                    ; the last digit is always sent (so that 0 prints as "0")
    brne  skip
emit:
    ldi   r19, 1
    ldi   r18, '0'
    add   r18, r22
    push  r30                       ; uart_putc does not touch Z, but keep the rule simple: nothing hidden
    push  r31
    rcall uart_putc
    pop   r31
    pop   r30
skip:
    dec   r23
    brne  next_digit
    ret

; ---------------------------------------------------------------------------------------------------------------
; button_down() -> r24 = 1 when the button is pressed, else 0.  The pin reads 0 when pressed (pull-up, button to ground).
button_down:
    clr   r24
    sbis  PIND, BUTTON              ; skip the next instruction if the pin is 1 (not pressed)
    inc   r24
    ret

; wait_release(): wait until the button is up, then 20 ms more, so that contact bounce is over.  Clobbers r18, r22-r25.
wait_release:
    rcall button_down
    tst   r24
    brne  wait_release
    rcall ms_now
    movw  r22, r24
1:  rcall ms_now
    sub   r24, r22
    cpi   r24, 20
    brlo  1b
    ret

; rand16(): advance the 16-bit pseudo-random generator (a Galois LFSR, taps 0xB400) and return it in r25:r24.
rand16:
    lds   r24, lfsr
    lds   r25, lfsr+1
    lsr   r25                       ; shift right; the bit that falls out goes to the carry flag
    ror   r24
    brcc  1f
    ldi   r18, 0xB4
    eor   r25, r18
1:  sts   lfsr, r24
    sts   lfsr+1, r25
    ret

; ---------------------------------------------------------------------------------------------------------------
reset:
    ldi   r16, lo8(RAMEND)          ; the stack grows down from the top of the SRAM
    out   SP_L, r16
    ldi   r16, hi8(RAMEND)
    out   SP_H, r16
    sbi   DDRB, LED                 ; PB5 is an output
    cbi   DDRD, BUTTON              ; PD2 is an input ...
    sbi   PORTD, BUTTON             ; ... with the pull-up on: it reads 1 until the button connects it to ground
    ldi   r16, 0                    ; Timer 1: CTC mode, clk/64 = 250 kHz, TOP = 249: one compare match per millisecond
    sts   TCCR1A, r16
    ldi   r16, hi8(249)
    sts   OCR1AH, r16               ; 16-bit register: high byte first
    ldi   r16, lo8(249)
    sts   OCR1AL, r16
    ldi   r16, (1<<OCIE1A)
    sts   TIMSK1, r16               ; enable the compare-match interrupt
    ldi   r16, (1<<WGM12)|(1<<CS11)|(1<<CS10)
    sts   TCCR1B, r16               ; choosing a clock starts the timer
    rcall uart_init
    sei                             ; interrupts on
    ldi   r30, lo8(msg_title)
    ldi   r31, hi8(msg_title)
    rcall uart_puts

game:
    ldi   r30, lo8(msg_start)
    ldi   r31, hi8(msg_start)
    rcall uart_puts
wait_start:                         ; wait for the first press: its timing is the seed of the random generator
    rcall button_down
    tst   r24
    breq  wait_start
    lds   r16, TCNT1L               ; where the 1 ms counter happened to be, plus the milliseconds
    rcall ms_now
    eor   r16, r24
    ori   r25, 1                    ; never seed with 0 (the generator would stay at 0)
    sts   lfsr, r16
    sts   lfsr+1, r25
    ldi   r17, 16
1:  rcall rand16                    ; stir it a little
    dec   r17
    brne  1b
    andi  r25, 0x07                 ; r25:r24 = 0..2047
    subi  r24, lo8(65536-1000)     ; AVR has no 16-bit add-immediate: subtracting -1000 adds 1000
    sbci  r25, hi8(65536-1000)     ; (subi, then sbci for the high byte and the borrow)
    movw  r14, r24                  ; r15:r14 = how long to wait
    rcall wait_release
    rcall ms_now
    movw  r12, r24                  ; r13:r12 = the time we started waiting
early_loop:
    rcall button_down
    tst   r24
    brne  too_early
    rcall ms_now
    sub   r24, r12
    sbc   r25, r13
    cp    r24, r14                  ; waited long enough?
    cpc   r25, r15
    brlo  early_loop
    sbi   PORTB, LED                ; GO: the LED lights
    rcall ms_now
    movw  r12, r24                  ; the start of the race
react_loop:
    rcall button_down
    tst   r24
    brne  pressed
    rcall ms_now
    sub   r24, r12
    sbc   r25, r13
    cpi   r24, lo8(2000)            ; give up after two seconds
    ldi   r16, hi8(2000)
    cpc   r25, r16
    brlo  react_loop
    cbi   PORTB, LED
    ldi   r30, lo8(msg_slow)
    ldi   r31, hi8(msg_slow)
    rcall uart_puts
    rjmp  finish
pressed:
    rcall ms_now                    ; the moment of the press: stop the clock first, print afterwards
    sub   r24, r12
    sbc   r25, r13
    cbi   PORTB, LED
    push  r24
    push  r25
    ldi   r30, lo8(msg_reaction)
    ldi   r31, hi8(msg_reaction)
    rcall uart_puts
    pop   r25
    pop   r24
    rcall print_u16
    ldi   r30, lo8(msg_ms)
    ldi   r31, hi8(msg_ms)
    rcall uart_puts
    rjmp  finish
too_early:
    ldi   r30, lo8(msg_early)
    ldi   r31, hi8(msg_early)
    rcall uart_puts
finish:
    rcall wait_release
    rjmp  game

; ---------------------------------------------------------------------------------------------------------------
; Data kept in flash (read with lpm). Each string is padded to an even length, because flash is addressed in words.
powers:     .word 10000, 1000, 100, 10, 1
msg_title:  .asciz "Reaction timer\r\n"
            .balign 2
msg_start:  .asciz "Press the button to start.\r\n"
            .balign 2
msg_early:  .asciz "Too early!\r\n"
            .balign 2
msg_slow:   .asciz "Too slow.\r\n"
            .balign 2
msg_reaction: .asciz "Reaction: "
            .balign 2
msg_ms:     .asciz " ms\r\n"
            .balign 2

; Data kept in SRAM (not in the file: .bss only reserves the space).
.section .bss
.globl ms
ms:         .space 2                ; milliseconds since reset
lfsr:       .space 2                ; the random number generator's state
