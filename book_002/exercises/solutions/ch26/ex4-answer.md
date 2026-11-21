# Chapter 26, exercise 4: the baud rate

```
avr-objdump -D -b binary -m avr:5 out/avr_fw.bin | sed -n '/ ca:/,/ e0:/p'
```

`main` (at byte `0xca`, the target of the `call` at the end of the C start-up code that the reset vector jumps to) first stores `0x00` to `0xc5` (`UBRR0H`), `0x67` = 103 to `0xc4` (`UBRR0L`), and `0x18` to `0xc1` (`UCSR0B`: bits 4 and 3 are `RXEN0` and `TXEN0`), then prints the banner. Register names from `/usr/lib/avr/include/avr/iom328p.h` or the datasheet.
The formula `baud = f_osc / (16 (UBRR + 1))`: the binary contains only UBRR = 103, so the **pair** (clock, baud) is what is constrained: at 16 MHz it gives 9615 baud (0.16% above 9600), which is the standard rate. The clock is an assumption (the Uno's crystal), not something the binary says; the source comment says the same. A different clock would give a different rate for the same number.
