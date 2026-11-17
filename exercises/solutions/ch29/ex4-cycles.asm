; Exercise 4 (Chapter 29): how many cycles does a delay loop take?  The program calls delay() once with a counter of 1000
; and stops with  cli  and  sleep.  simrun reports the number of cycles when the processor sleeps.
; By hand, from the AVR Instruction Set Manual's cycle counts (jmp 3, rcall 3, ret 4 on a chip with a 2-byte program counter,
; ldi 1, subi 1, sbci 1, brne 2 when taken and 1 when not, cli 1, sleep 1):
;     jmp reset                                 3      (the vector entry the chip starts at)
;     rcall delay                               3
;     ldi, ldi, ldi                             3
;     the loop: 1000 passes of subi + sbci + sbci + brne = 5 cycles, except that the last brne is not taken (1, not 2):  5 * 1000 - 1 = 4999
;     ret                                       4
;     cli                                       1
;     sleep                                     1
; total: 3 + 3 + 3 + 4999 + 4 + 1 + 1 = 5014, which is what simrun reports.
.include "avr.inc"

.text
.globl __vectors
__vectors:
    jmp   reset                     ; 3 cycles

reset:
    rcall delay
    cli
    sleep

delay:
    ldi   r24, lo8(1000)
    ldi   r25, hi8(1000)
    ldi   r26, hlo8(1000)
1:  subi  r24, 1
    sbci  r25, 0
    sbci  r26, 0
    brne  1b
    ret
