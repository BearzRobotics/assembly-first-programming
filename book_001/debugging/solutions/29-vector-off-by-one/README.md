# Solution — 29-vector-off-by-one  (SPOILER)

**Symptom:** the program never gets past the first letter of its banner. In the simulator (`make run` in the broken directory) the
serial line shows

```text
tx (no newline yet) "RRRRRRRRRRRRRRRRRRRRRRRRRRRRRRRRRRRRRRRRRRRRRRRRRRRRRRRRRRRRRRRRRRRRRRRRRRRRRRRRRRRRRRRRRRRRRRRRRRRRRRRRRRRRRRRR..."
```

No error, no crash, the LED never lights, and the button does nothing.

**Reading the symptom:** the banner is `Reaction timer`, and only its first letter, `R`, comes out, again and again. So the program is
*starting over* every time it has sent one character, about once a millisecond (a character takes 1.04 ms at 9600 baud). Something
restarts the chip once per millisecond, and the only thing in the program that happens once per millisecond is the Timer 1
compare-match interrupt.

**Root cause:** the interrupt vector table is one entry too long before the Timer 1 entry. Entry 10 (`TIMER1 CAPT`) was typed twice, so
`timer1_compa` is entry 12, not entry 11. The chip does not look for a name: when Timer 1 matches OCR1A it fetches the instruction at
word address 2 × 11 = 0x16 (byte address 0x2C). `llvm-objdump -d` shows what is there:

```text
      2c: 0c 94 36 00  	jmp	0x6c          <- entry 11 jumps to 0x6c, which is <unexpected>
      30: 0c 94 38 00  	jmp	0x70          <- entry 12 is the real handler, 0x70: nobody ever asks for it
```

and `unexpected` is `jmp reset`. Every compare match therefore restarts the program (this is also what avr-libc's startup code does with an
interrupt that has no handler, which is why this bug looks like "the board keeps rebooting"). The number 11 is the vector number of
`TIMER1_COMPA` in the datasheet's interrupt table and in avr-libc's `iom328p.h` (`TIMER1_COMPA_vect_num`).

**Fix:** delete the extra line (`fixed.asm`). Better, make the assembler check the position of every entry, as `reaction.asm` does:

```gas
.macro vector n, label
.if (. - __vectors) != (\n) * 4
    .error "vector \n is at the wrong address"
.endif
    jmp \label
.endm
```

With that macro the broken table does not assemble: `error: vector 11 is at the wrong address`.

**Lesson:** an interrupt vector is a *position*, not a name. A table that is one entry off sends every interrupt to its neighbour's
handler, and in a program with no operating system nothing reports it. Two habits help: let the assembler check the table
(`.if`/`.error`), and give every unused vector a handler that does something visible (here it restarts; a handler that lights an LED or
sends `?` is easier to notice).
