# Chapter 29, documentation exercise - answers (each one re-checked by `check_ch29.py`)

1. **UBRR0 for 115200 baud at 16 MHz.** The datasheet's formulas: `UBRR = f / (16 * baud) - 1` in normal mode (U2X0 = 0) and
   `f / (8 * baud) - 1` in double-speed mode (U2X0 = 1). For 115200 baud: 7.68 and 16.36, so **8** and **16**. The real speeds are
   16 000 000 / (16 * 9) = 111 111 baud (error -3.5 %) and 16 000 000 / (8 * 17) = 117 647 baud (error +2.1 %). Both are
   within what a receiver tolerates for 8N1 only just; this is why 9600 (UBRR0 = 103, error 0.2 %) is the default in this chapter.
   The datasheet's table "Examples of UBRRn Settings" lists the same numbers; check the row for 16 MHz and 115.2k yourself.
2. **Timer 1 clock select.** `CS12:CS10` in TCCR1B: `001` = clk/1, `010` = clk/8, `011` = clk/64, `100` = clk/256, `101` = clk/1024,
   `000` = stopped (and `110`, `111` = external clock on pin T1). With `OCR1A = 9999` in CTC mode the period is `10000 * prescaler / 16 MHz`:
   0.625 ms, 5 ms, 40 ms, 160 ms and 640 ms. `doc-prescale.asm` measures them in the simulator (LED edges one period apart).
3. **Instruction timing** (AVR Instruction Set Manual, the "Cycles" row of each instruction; ATmega328P, 16-bit program counter): `nop` 1,
   `ldi` 1, `lds`/`sts` 2, `lpm` 3, `sbi`/`cbi` 2, `push`/`pop` 2, `adiw`/`sbiw` 2, `mul` 2, `rjmp` 2, `jmp` 3, `rcall` 3, `ret` 4 (measured as part of a call-and-return chain), `reti` 4 (from the manual: not measured here),
   `brne` 1 if not taken and 2 if taken. `check_ch29.py` runs each one 100 times in the simulator and divides.
4. **INT0** is interrupt vector number 1: word address 0x0002, byte address 0x0004 (each entry is a 2-word `jmp`); the reset vector
   is entry 0 (the table in the datasheet's "Interrupts" chapter; `INT0_vect_num` is 1 in avr-libc's `iom328p.h`).
5. **Pins.** The L LED is on **PB5** (Uno pin 13). The USB-serial port is **PD0 = RXD** and **PD1 = TXD** (Uno pins 0 and 1): this is
   why a sketch that uses pins 0 and 1 as ordinary I/O disturbs the serial monitor. (Uno R3 schematic; datasheet, "Pin Configurations".)
