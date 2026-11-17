; Exercise 5 (Chapter 29): a table in FLASH.  The squares 0, 1, 4, ..., 81 are kept as bytes in the program (read with lpm,
; because flash is a different address space from the SRAM: lds cannot reach it) and printed as "0 1 4 9 ... 81".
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
    ldi   r16, (1<<TXEN0)
    sts   UCSR0B, r16
    ldi   r16, (1<<UCSZ01)|(1<<UCSZ00)
    sts   UCSR0C, r16
    ldi   r30, lo8(squares)
    ldi   r31, hi8(squares)
    ldi   r20, 10                   ; ten entries
next:
    lpm   r24, Z+                   ; r24 = the next square (0..81)
    clr   r22                       ; r22 = tens digit
tens:
    cpi   r24, 10
    brlo  ones
    subi  r24, 10
    inc   r22
    rjmp  tens
ones:
    tst   r22
    breq  1f                        ; no tens digit: skip it
    ldi   r18, '0'
    add   r18, r22
    rcall putc
1:  ldi   r18, '0'
    add   r18, r24
    rcall putc
    dec   r20
    breq  done
    ldi   r18, ' '
    rcall putc
    rjmp  next
done:
    ldi   r18, '\r'
    rcall putc
    ldi   r18, '\n'
    rcall putc
    cli
    sleep

putc:
    lds   r19, UCSR0A
    sbrs  r19, UDRE0
    rjmp  putc
    sts   UDR0, r18
    ret

squares: .byte 0, 1, 4, 9, 16, 25, 36, 49, 64, 81
