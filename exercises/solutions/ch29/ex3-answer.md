# Chapter 29, exercise 3 - a different pin

The pins are named in one place, `avr.inc`:

```text
.equ LED,    5       ; PB5 = Uno pin 13
.equ BUTTON, 2       ; PD2 = Uno pin 2
```

wrapped in `.ifndef`, so that `llvm-mc --defsym LED=0 --defsym BUTTON=3` moves them without editing a file. Pin 8 on the Uno
header is **PB0**; pin 3 is **PD3** (the datasheet's pin table and the Uno schematic give the mapping: Uno pins 8 to 13 are PB0 to
PB5, Uno pins 0 to 7 are PD0 to PD7). The program uses `DDRB`/`PORTB` for the LED and `DDRD`/`PORTD`/`PIND` for the button, so
the two numbers are bit numbers *within those ports*; moving the LED to another **port** (Uno pin A0 is PC0) means changing the
register names as well.

Check: assemble `reaction.asm` with the two `--defsym`s and run `simrun reaction.elf --led B0 --button D3 --press ...`:
the LED events are for pin `B0`, and the game plays exactly as before (`check_ch29.py` does this).
