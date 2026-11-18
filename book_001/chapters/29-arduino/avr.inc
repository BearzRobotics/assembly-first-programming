; avr.inc - names for the ATmega328P registers and bits this chapter uses (assembled with llvm-mc -triple=avr -mcpu=atmega328p).
; Source: the ATmega328P datasheet, "Register Summary". check_ch29.py compares every value below with avr-libc's iom328p.h.
;
; Registers up to 0x3F are in the I/O space: use in, out, sbi, cbi, sbis, sbic with these numbers.
; Registers from 0x60 up are in the data space only ("extended I/O"): use lds and sts with these numbers.
; (The datasheet prints both numbers for the low registers: PORTB is "0x25 (0x05)". The data-space number is the I/O number + 0x20.)

; ---- the processor
.equ SP_L,   0x3D           ; stack pointer, low and high byte (llvm-mc reserves the names SPL and SPH for itself)
.equ SP_H,   0x3E
.equ SREG,   0x3F           ; status register: I T H S V N Z C
.equ RAMEND, 0x08FF         ; the last byte of the 2 KiB of SRAM (the SRAM starts at 0x0100)

; ---- ports (each port has three registers: PINx reads the pins, DDRx 1 = output, PORTx the output value or the pull-up)
.equ PINB,   0x03
.equ DDRB,   0x04
.equ PORTB,  0x05
.equ PIND,   0x09
.equ DDRD,   0x0A
.equ PORTD,  0x0B

; ---- timer 1 (16 bits) and timer 0 (8 bits)
.equ TCCR1A, 0x80           ; data space only
.equ TCCR1B, 0x81
.equ TCNT1L, 0x84
.equ TCNT1H, 0x85
.equ OCR1AL, 0x88
.equ OCR1AH, 0x89
.equ TIMSK1, 0x6F
.equ TIFR1,  0x16           ; I/O space
.equ TCNT0,  0x26           ; I/O space
.equ WGM12,  3              ; in TCCR1B: clear the timer when it reaches OCR1A (CTC mode)
.equ CS10,   0              ; in TCCR1B: clock select bits; 011 = clk/64
.equ CS11,   1
.equ CS12,   2              ; 100 = clk/256
.equ OCIE1A, 1              ; in TIMSK1: interrupt when the timer reaches OCR1A
.equ OCF1A,  1              ; in TIFR1:  the flag for that

; ---- USART0 (the serial port wired to the USB chip, Uno pins 0 and 1)
.equ UCSR0A, 0xC0
.equ UCSR0B, 0xC1
.equ UCSR0C, 0xC2
.equ UBRR0L, 0xC4
.equ UBRR0H, 0xC5
.equ UDR0,   0xC6
.equ RXC0,   7              ; in UCSR0A: a received byte is waiting in UDR0
.equ UDRE0,  5              ; in UCSR0A: the transmit buffer is empty, UDR0 may be written
.equ RXEN0,  4              ; in UCSR0B: receiver enable
.equ TXEN0,  3              ; in UCSR0B: transmitter enable
.equ UCSZ00, 1              ; in UCSR0C: with UCSZ01, 8 data bits
.equ UCSZ01, 2

; ---- the Uno's wiring used here (a program may be assembled with --defsym LED=0 to move the LED: see exercise 3)
.ifndef LED
.equ LED,    5              ; PB5 = Uno pin 13, the "L" LED on the board
.endif
.ifndef BUTTON
.equ BUTTON, 2              ; PD2 = Uno pin 2, a push-button to ground
.endif
.equ BAUD_UBRR, 103         ; 9600 baud at 16 MHz: 16000000 / (16 * 9600) - 1 = 103.17, rounded to 103
