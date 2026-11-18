; hello.asm - send a line over the serial port (USART0, 9600 baud, 8N1): on a real Uno it appears on the Serial Monitor
; of whatever is on the other end of the USB cable. The text is in flash; lpm reads it into a register.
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
    ldi   r16, 0                    ; baud rate: UBRR0 = 103 (see avr.inc), high byte first
    sts   UBRR0H, r16
    ldi   r16, BAUD_UBRR
    sts   UBRR0L, r16
    ldi   r16, (1<<TXEN0)           ; transmitter on (the pin PD1 now belongs to the USART)
    sts   UCSR0B, r16
    ldi   r16, (1<<UCSZ01)|(1<<UCSZ00) ; 8 data bits, no parity, 1 stop bit
    sts   UCSR0C, r16
    ldi   r30, lo8(message)         ; Z (r31:r30) = the address of the text in FLASH
    ldi   r31, hi8(message)
next:
    lpm   r24, Z+                   ; r24 = the byte of flash at Z, then Z = Z + 1
    tst   r24                       ; the text ends with a 0 byte
    breq  done
wait:
    lds   r25, UCSR0A
    sbrs  r25, UDRE0                ; wait until the transmit buffer is empty
    rjmp  wait
    sts   UDR0, r24                 ; writing UDR0 starts sending the byte: 10 bit times at 9600 baud
    rjmp  next
done:
    cli                             ; the simulator stops when the processor sleeps with interrupts off
    sleep
    rjmp  done                      ; (on a real board a woken-up chip must not run off the end)

message: .asciz "Hello from the Uno\r\n"
