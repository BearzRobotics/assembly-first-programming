# Chapter 29 — Arduino Uno R3: Physical Input and Output

<!-- diagrams: 10 -->

**Prerequisites:** Chapters 2 to 9 (registers, memory, flags, loops, functions, the stack), Chapter 24 (what a linker does), and Chapter 27 (a program with no operating system under it). This is the third of four short **capstone** chapters. They show the same ideas on machines that are not a Linux process, give fewer instructions than the earlier chapters, and expect more reading of documentation.

**By the end of this chapter you can:**
- Say what is inside an Arduino Uno R3's microcontroller (an ATmega328P) and why its memory is split into **flash**, **SRAM**, and **registers** that are all addressed differently.
- Read the datasheet's register summary and use **I/O registers** to turn an LED on, read a push-button, send serial text, and run a timer.
- Write an **interrupt routine**, place it in the **vector table**, and explain what it must save and why.
- Assemble, link, and convert a program for an AVR with `llvm-mc`, `ld.lld`, and `llvm-objcopy`, and say what you would type to upload it with `avrdude`.
- Test a program that talks to physical hardware **without the hardware**, in a simulator, with scripted button presses and a clock you can trust.
- Build a **reaction timer**: the LED lights after a random wait, you press a button, and the board reports your time in milliseconds over the USB cable.

This is not a blinking-LED chapter. The LED is the output of a program that reads a button, measures time, and reports a result.

## 29.1 The smallest computer in the book

The **Arduino Uno R3** is a small circuit board around one chip, an **ATmega328P** from Microchip (the company that bought Atmel, which designed it). That chip contains a processor, memory, and the circuits that talk to the outside world, all in one 28-pin package. The processor is an **AVR**: an 8-bit design, so a register holds one byte, not eight.

| | ATmega328P on the Uno |
|---|---|
| Clock | 16 MHz crystal: 16 million cycles per second, one cycle = 62.5 ns |
| **Flash** (program memory) | 32 KiB = 16,384 two-byte words; holds the program, and keeps it with the power off |
| **SRAM** (data memory) | 2 KiB; holds variables and the stack; empty at power-up |
| EEPROM | 1 KiB of memory that keeps its contents when written; not used in this chapter |
| Operating system | none. The chip starts running your first instruction when the reset ends |

There is nothing between your program and the chip. No loader, no `_start`, no `exit`, no system call. The program *is* the system: when it ends, the processor keeps running whatever bytes come next, so a program either loops forever or puts the processor to sleep.

The things the chip can do besides computing are done by **peripherals**: a timer counts cycles, a serial port (the **USART**) sends and receives bytes, and **ports** connect pins to your program. You use a peripheral by reading and writing its **registers**, which are bytes at fixed addresses. Most of this chapter is learning to read the manual's table of them.

```text
 Uno R3 header                       ATmega328P port bit        used in this chapter
 -------------                       -------------------        --------------------
 pin 0   (RX)  <------ USB chip ----  PD0  (RXD, USART0)        serial: receive
 pin 1   (TX)  ------> USB chip ----> PD1  (TXD, USART0)        serial: send
 pin 2                                PD2                        the push-button, to GND
 pin 3 ... pin 7                      PD3 ... PD7
 pin 8 ... pin 12                     PB0 ... PB4
 pin 13  ---- the "L" LED on the board  PB5                      the LED
 A0 ... A5                            PC0 ... PC5

 pins 0..7  = port D, bit 0..7        pins 8..13 = port B, bit 0..5       A0..A5 = port C, bit 0..5
```

> **Look it up.** The **ATmega328P datasheet** (Microchip document DS40002061) is the authority for everything in this chapter: the register summary at its end, and the chapters on the CPU core, memories, interrupts, I/O ports, Timer/Counter1, and the USART. The **AVR Instruction Set Manual** (DS40002198) lists every instruction with its encoding, its flags and its cycle count. Both are free to download: [datasheet](https://ww1.microchip.com/downloads/en/DeviceDoc/ATmega48A-PA-88A-PA-168A-PA-328-P-DS-DS40002061A.pdf), [instruction set manual](https://ww1.microchip.com/downloads/en/DeviceDoc/AVR-InstructionSet-Manual-DS40002198.pdf). The pin mapping above is the Arduino documentation's [Uno R3 page](https://docs.arduino.cc/hardware/uno-rev3/) and its schematic.

## 29.2 Three address spaces

On a PC (Chapter 4) one address means one byte of memory, and code and data live in the same space. An AVR is a **Harvard architecture**: the program and the data are in **different address spaces** and are reached with different instructions.

```text
 FLASH (program space)                    DATA space
 addressed in 16-bit WORDS by the         addressed in BYTES by lds, sts, ld, st, ...
 program counter, as BYTES by lpm
                                          0x0000 +--------------------+
 0x0000 +--------------------+                   | r0 ... r31         | the 32 registers
        | interrupt vectors  | 26 entries 0x0020 +--------------------+
 0x0068 |--------------------|                   | I/O registers      | PORTB, DDRB, SREG, ...
        | your code          |                   |                    | (in/out/sbi/cbi reach
        | your constants     |                   |                    |  0x00..0x3F as I/O numbers)
        |                    |           0x0060 +--------------------+
 0x3FFF +--------------------+                   | extended I/O       | timer 1, USART0 (lds/sts)
  16,384 words = 32 KiB                  0x0100 +--------------------+
                                                 | SRAM, 2 KiB        | variables first, then free
                                                 |                    | space, then the stack
                                         0x08FF +--------------------+ (the stack grows down) RAMEND
```

Two consequences you meet at once.

**Flash is not RAM.** A string or a table kept in the program is in flash, and `lds` cannot read it. The instruction **`lpm`** ("load from program memory") reads one byte of flash at the address in the register pair **Z**. Writing to flash while running is a different, rarely used operation, so for a program like this one flash is read-only, and variables go in SRAM.

**The registers are also memory.** The 32 registers are data addresses 0x00 to 0x1F, and the peripheral registers follow. The datasheet prints the I/O registers with *two* addresses: PORTB is "0x25 (0x05)". The number in parentheses is the **I/O address**, used by `in`, `out`, `sbi`, `cbi`, `sbis`, and `sbic`; the other is the **data address**, used by `lds` and `sts`, and it is the I/O address plus 0x20. Registers above 0x5F have only a data address, so only `lds` and `sts` reach them. [`avr.inc`](avr.inc) holds every name this chapter uses, with the number you must give to the instruction family that reaches it, and `check_ch29.py` compares all of them with the header that ships with the AVR C library:

<!-- expect: grep -E '^#define PINB ' /usr/lib/avr/include/avr/iom328p.h | tr -s ' ' => _SFR_IO8(0x03) -->
<!-- expect: grep -E '^#define DDRB ' /usr/lib/avr/include/avr/iom328p.h | tr -s ' ' => _SFR_IO8(0x04) -->
<!-- expect: grep -E '^#define PORTB ' /usr/lib/avr/include/avr/iom328p.h | tr -s ' ' => _SFR_IO8(0x05) -->

`PINB` is 0x03, `DDRB` is 0x04, and `PORTB` is 0x05 (the header writes them as `_SFR_IO8(0x03)`, `_SFR_IO8(0x04)`, and `_SFR_IO8(0x05)`).

## 29.3 Registers, flags, and instructions

```text
 r0   r1   r2   ...  r15       r16  r17  ...  r25    r26 r27   r28 r29   r30 r31
 +----+----+----+---+----+    +----+----+---+----+   +---+---+ +---+---+ +---+---+
 |    |    |    |   |    |    |    |    |   |    |   | XL| XH| | YL| YH| | ZL| ZH|
 +----+----+----+---+----+    +----+----+---+----+   +---+---+ +---+---+ +---+---+
  any instruction              ldi, subi, andi,        X = r27:r26   Y = r29:r28   Z = r31:r30
  can use r0..r31              cpi, ori, sbci need     16-bit pointers into the data space
                               r16..r31                (ld, st); Z also points into flash (lpm)

 SREG (the status register, I/O address 0x3F):
   bit   7    6    5    4    3    2    1    0
       +----+----+----+----+----+----+----+----+
       | I  | T  | H  | S  | V  | N  | Z  | C  |     I = interrupts enabled   Z = zero   C = carry
       +----+----+----+----+----+----+----+----+     S = N xor V (signed less-than)
```

The instruction set will look familiar in spirit and strange in detail:

- There are **32 registers of 8 bits**, and **no memory operands**: every calculation is on registers, and data moves in and out with `lds`/`sts` (direct address) or `ld`/`st` (through X, Y, or Z). 16-bit values live in **register pairs** (`r25:r24`), and the instructions that work on a whole pair are few: `movw` copies one, `adiw` and `sbiw` add or subtract a small constant (0 to 63). Everything else is done a byte at a time, with the carry flag joining the bytes: `add` then `adc`, `sub` then `sbc`, `cp` then `cpc`.
- **Immediate operands** (`ldi`, `subi`, `sbci`, `cpi`, `andi`, `ori`) work only on `r16` to `r31`. There is no `addi`: adding 1000 is subtracting 65536 − 1000, which is why `reaction.asm` writes `subi r24, lo8(65536-1000)` and `sbci r25, hi8(65536-1000)`.
- Almost every instruction takes **one cycle**; loads and stores, `push` and `pop`, `sbi`, and branches that are taken take two; `lpm` takes three; `rcall` three; `ret` and `reti` four. A program's running time is therefore something you can *add up*, and Exercise 4 does.
- `sbi`, `cbi`, `sbis`, `sbic` set, clear, and test **one bit** of an I/O register, with no register needed and no other bit disturbed. They reach only I/O addresses 0x00 to 0x1F, which is where the ports are.
- The stack pointer is two I/O registers (`SP_L`, `SP_H` in `avr.inc`: LLVM's assembler reserves the names `SPL` and `SPH`). `push` stores at SP and **then** decrements; `rcall` pushes the two-byte return address. The program sets SP to `RAMEND`, the last byte of SRAM, so that the stack grows down from the top.

> **Look it up.** The AVR Instruction Set Manual lists, for each instruction, its operation, its **flags**, and its **cycle count**. Look up `adiw`, `sbis`, `lpm`, and `reti`. Find the instructions that exist only on some AVR chips (`jmp` and `call` need more than 8 KiB of flash). Chapter 4's habit applies: *read the entry before you use the instruction*.

## 29.4 The tools, and a first program

The book's main path uses the LLVM tools you already know, with the AVR target:

```console
$ llvm-mc -filetype=obj -triple=avr -mcpu=atmega328p -g -I . -o blink.o blink.asm
$ ld.lld --image-base=0 -T link.ld -e __vectors -o blink.elf blink.o
$ llvm-objcopy -O ihex blink.elf blink.hex
```

`llvm-mc` assembles for the **`avr`** target and the **`atmega328p`** CPU (it checks that every instruction exists on that chip). `ld.lld` links. The linker script [`link.ld`](link.ld) says where things go: code at **flash address 0**, and the SRAM, which an AVR ELF file addresses at `0x800000` plus the data address, starting at `0x800100`. `--image-base=0` stops the linker placing the ELF header at address 0, and the last command writes **Intel HEX**, the text format that uploaders read. [`Makefile`](Makefile) has the rules:

<!-- expect: make -n -B blink.hex => ld.lld --image-base=0 -T link.ld -e __vectors -o blink.elf blink.o -->
<!-- expect: make -n -B blink.hex => llvm-objcopy -O ihex blink.elf blink.hex -->

> **Look it up.** `llvm-mc`'s AVR support is part of LLVM; see the [target documentation](https://llvm.org/docs/CodeGenerator.html) for how targets are organised, and run `llvm-mc --version` to see that `avr` is among the registered targets. The same program can be built with GNU's `avr-as` and `avr-ld` (package `binutils-avr`): the instructions are the same, the directives and the way you write `lo8(x)` differ slightly. In this chapter `avr-gcc` is used for only one thing: to show what the C compiler makes of the same code (§29.10).

The first program, [`blink.asm`](blink.asm), is the usual one with one improvement: it says how long it takes.

<!-- listing: blink.asm:8-32 -->
```gas
__vectors:
    jmp   reset                     ; entry 0: the chip starts here after a reset

reset:
    sbi   DDRB, LED                 ; PB5 is an output (DDRB bit 5 = 1)
blink:
    sbi   PORTB, LED                ; LED on: set bit 5 of PORTB (one instruction, two cycles)
    rcall delay
    cbi   PORTB, LED                ; LED off
    rcall delay
    rjmp  blink

; delay(): about half a second at 16 MHz. A 24-bit counter in r26:r25:r24 counts down from 1,599,998 to 0.
; Each pass of the loop is subi (1 cycle) + sbci (1) + sbci (1) + brne (2 cycles when it jumps, 1 when it falls through).
; One pass = 5 cycles, the last one 4: the loop takes 5 * 1,599,998 - 1 cycles, and delay() 5 * 1,599,998 + 9 in all
; (rcall 3, three ldi 3, ret 4, plus the loop).  Exercise 4 asks you to check that number.
delay:
    ldi   r24, lo8(1599998)
    ldi   r25, hi8(1599998)
    ldi   r26, hlo8(1599998)
1:  subi  r24, 1
    sbci  r25, 0
    sbci  r26, 0
    brne  1b
    ret
```

Three things in it are new. **`DDRB`** is the *data direction register*: bit *n* = 1 makes pin *n* of port B an output (0, the reset value, an input). **`PORTB`** holds the value a pin outputs. And the 24-bit counter takes three registers, because there is no 24-bit anything: `subi` then `sbci`, `sbci` is a three-byte subtraction, and `brne` tests the zero flag the *last* of them left, which is set only if all three bytes were zero (`sbci` clears `Z` unless the result is zero *and* `Z` was already set).

### Testing a program that has pins

A real board makes you look at an LED and count. The simulator can do better: it can **tell you when the pin changed**, to the microsecond, and run the same program the same way every time. The chapter's test program, [`sim/simrun.c`](sim/simrun.c), is about 130 lines of C on top of **libsimavr**, the library inside the `simavr` simulator. It loads the ELF file, runs the chip, prints each change of a pin and each line of serial output with the **simulated** time (never the wall clock), and can press the button and send bytes at times you give it.

```text
   simrun reaction.elf --press 100ms 30ms --press 3500ms 30ms
        |
        |   script: "at 100 ms pull PD2 low, at 130 ms let it go"
        v
   +-------------------------- libsimavr ---------------------------+
   |  ATmega328P: your flash image, SRAM, registers, timers, USART  |
   |      ^  PD2 (pull-up: 1 = released, 0 = pressed)               |
   |      |                                      PB5 ---> "LED on"  |
   |   harness                                   TXD ---> "tx ..."  |
   +----------------------------------------------------------------+
        |
        v   [ 3008.006 ms] LED B5 on    (simulated time: cycles / 16 MHz)
```

<!-- run: ./sim/simrun blink.elf --max 1.6s -->
```text
[       0.000 ms] LED B5 off
[       0.000 ms] LED B5 on
[     500.000 ms] LED B5 off
[    1000.000 ms] LED B5 on
[    1500.000 ms] LED B5 off
end: max time after 25600000 cycles
```

The first line is the pin becoming an **output** (driven low, at the very start of the run); then the LED is on for 500 ms and off for 500 ms. The delay loop is exact to a few microseconds: 25,600,000 cycles at 16 MHz is exactly 1.6 s.

> **Look it up.** [simavr](https://github.com/buserror/simavr) is the simulator and its library; `man simavr` lists the program's own options (it can load a `.hex` or `.elf`, trace, and wait for a debugger). To build `simrun`, install the development package (`sudo apt install libsimavr-dev`); `make` in this directory builds it.

## 29.5 Ports: the registers behind a pin

Each port has three registers, and the datasheet's I/O-ports chapter has the table:

```text
   DDRx bit   PORTx bit   the pin is...                          PINx bit reads
   --------   ---------   ------------------------------------   ---------------------
      1           0       an OUTPUT driven low (0 V)             the voltage on the pin
      1           1       an OUTPUT driven high (5 V)            the voltage on the pin
      0           0       an INPUT, floating (Hi-Z)              the voltage on the pin
      0           1       an INPUT with the PULL-UP on           the voltage on the pin
                          (about 20 to 50 kilo-ohms to 5 V)

   push-button wiring:        5 V ---[ pull-up, inside the chip ]---+--- PD2 (reads 1)
                                                                    |
                                                          button ---+--- GND  (closed: PD2 reads 0)
```

A push-button between a pin and ground, with the pull-up on, reads **1 when released and 0 when pressed**. That reversed sense (a pressed button is a 0) is a habit of microcontroller code. The program in §29.8 turns the pull-up on with `sbi PORTD, BUTTON` after clearing `DDRD` bit 2 to make the pin an input, and reads the pin with `sbis PIND, BUTTON`, "skip the next instruction if the bit is set", that is, *if the button is not pressed*.

One more thing the datasheet's "Toggling the Pin" says: **writing a 1 to a bit of `PINx` toggles the corresponding bit of `PORTx`**. So `sbi PINB, LED` flips the LED in one instruction. Exercise 1 uses it in an interrupt routine, where it has the great advantage of using no register that would have to be saved.

## 29.6 Serial: the USART

The chip's **USART0** is wired, on the board, through a second chip to the USB connector. A program that writes bytes into it appears as text on the computer at the other end of the cable. At 9600 **baud** (bits per second), with **8 data bits, no parity, 1 stop bit**:

```text
   line idle (1)  start  D0  D1  D2  D3  D4  D5  D6  D7  stop   idle
   ______________      ___ ___ ___ ___ ___ ___ ___ ___ ___ ____________
                 |_____|   X   X   X   X   X   X   X   X |
                  0                                  (low bit first)    1
                 <----- 10 bit times = 10 / 9600 s = 1.0417 ms per byte ----->
```

[`hello.asm`](hello.asm) sends a line. The text is kept in flash, and `lpm` fetches it:

<!-- listing: hello.asm:10-35 -->
```gas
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
```

Everything in it is a register from the datasheet. **`UBRR0`** sets the speed: `UBRR = f / (16 × baud) − 1`, and for 16 MHz and 9600 baud that is 103.17, so **103**, which makes the real speed 9615 baud (0.2% too fast, which a receiver does not notice). **`UCSR0B`** switches the transmitter on, **`UCSR0C`** chooses the frame, and **`UDRE0`** in `UCSR0A` is "the data register is empty": the program waits for it and then writes the byte to `UDR0`. Sending a byte takes 1.04 ms, thousands of cycles, so a program that sends a lot polls this flag all the time or sends from an interrupt.

<!-- run: ./sim/simrun hello.elf -->
```text
[      21.742 ms] tx "Hello from the Uno"
end: sleeping after 347894 cycles
```

The 18 characters and the two bytes of the line ending `\r\n` take about 21 ms. The run ends by itself because the program executes `cli` (interrupts off) and then `sleep`: the simulator stops when the processor sleeps and nothing can wake it. On a real chip the datasheet says `sleep` has an effect only after the `SE` bit in `SMCR` is set (see its chapter on power management and sleep modes), so there the program continues to `rjmp done`, an endless loop, which is the right way to end any AVR program.

> **Look it up.** In the datasheet's USART0 chapter find the table of **UBRR settings** for 16 MHz. What is the error at 115200 baud, with and without the double-speed bit `U2X0`? Which of the two would you choose? The answer, and why 9600 is used here, is in the solution to the documentation exercise.

## 29.7 Time: Timer/Counter1 and interrupts

A delay loop keeps the processor busy and is only as accurate as your arithmetic. The chip has hardware for time: **Timer/Counter1**, a 16-bit counter that counts a divided-down copy of the clock by itself, and can **compare** itself with a value and tell you when they match.

```text
   16 MHz clock --[ prescaler /64 ]--> 250 kHz ---> TCNT1 counts 0, 1, 2, ..., 249, 0, 1, ...
                                                    (CTC mode: at TCNT1 = OCR1A = 249 it is
                                                     cleared on the next count)
   TCNT1   249 |                  /|                    /|                    /|
               |                /  |                  /  |                  /  |
         125   |              /    |                /    |                /    |
               |            /      |              /      |              /      |
           0   +----------/--------+------------/--------+------------/--------+---> time
                         0 ms     1 ms        2 ms     3 ms     (250 counts x 4 us = 1 ms)
                                   ^                    ^
                                   | OCF1A flag set     | if OCIE1A is 1: INTERRUPT
   period = (OCR1A + 1) x prescaler / 16 MHz = 250 x 64 / 16,000,000 s = 1 ms
```

Three registers set it up. **`TCCR1B`** selects the **mode** (bit `WGM12` = 1: "clear the timer on match", called CTC) and the **clock** (`CS11` and `CS10` = 1: divide by 64; choosing any clock starts the counter). **`OCR1A`** is the value to match: 249, because counting 0 to 249 is 250 counts, 250 × 4 µs = 1 ms. **`TIMSK1`**'s `OCIE1A` bit allows the match to cause an **interrupt**.

An **interrupt** makes the processor stop what it is doing, finish the current instruction, push the address of the next one, and jump to a fixed place in flash: the **vector** for that event. The vectors are a table at the very start of flash, one entry per event, in a fixed order that the datasheet lists:

```text
  word  byte                                   word  byte
  0x00  0x00  jmp reset            (entry  0)   0x16  0x2C  jmp timer1_compa   (entry 11)  <- 1 ms tick
  0x02  0x04  jmp unexpected       (INT0, 1)    0x18  0x30  jmp unexpected     (T1 COMPB, 12)
  0x04  0x08  jmp unexpected       (INT1, 2)    ...
  ...                                           0x30  0x60  jmp unexpected     (TWI, 24)
  0x0E  0x1C  jmp unexpected       (T2 COMPA, 7) 0x32  0x64  jmp unexpected    (SPM READY, 25)
  0x14  0x28  jmp unexpected       (T1 CAPT, 10) 0x34  0x68  <- your code starts here
  entry n is at word address 2n (byte 4n): each entry is one jmp, two words
```

The table is the first thing in [`reaction.asm`](reaction.asm). The assembler can check it, with a macro that fails to assemble if an entry is not where the chip will look for it:

<!-- listing: reaction.asm:11-23 -->
```gas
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
```

<!-- run: llvm-objdump -d --mcpu=atmega328p reaction.elf | sed -n '/<__vectors>:/,+4p' | tr -s '\t ' ' ' -->
```text
00000000 <__vectors>:
 0: 0c 94 a7 00 jmp 0x14e
 4: 0c 94 34 00 jmp 0x68
 8: 0c 94 34 00 jmp 0x68
 c: 0c 94 34 00 jmp 0x68
```

Entry 0 jumps to `reset` (at 0x14e), and entries 1, 2, 3 jump to `unexpected`, at 0x68. The entry for Timer 1's match is entry 11, at byte address 0x2C; it is the only one that goes somewhere else:

<!-- run: llvm-objdump -d --mcpu=atmega328p reaction.elf | grep -E '^ +(2c|30):' | tr -s '\t ' ' ' -->
```text
 2c: 0c 94 36 00 jmp 0x6c
 30: 0c 94 34 00 jmp 0x68
```

(`0x6c` is `timer1_compa`; `unexpected` is `jmp reset`, which is what an interrupt with no handler does here, and in avr-libc's startup code.)

### The interrupt routine

The tick routine runs 1000 times a second, in the middle of whatever the main program is doing. The main program does not know it ran. So the routine must leave **everything** as it found it: every register it uses, **and the flags in `SREG`**, because `adiw` changes them and the interrupted code may be between a `cp` and its `brne`.

<!-- listing: reaction.asm:54-70 -->
```gas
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
```

The hardware clears the **I flag** when it takes an interrupt, so no other interrupt interrupts this one; **`reti`** returns *and* sets I again. A plain `ret` would return with interrupts still off, and the program would run on with no clock. The stack during the routine:

```text
   before the interrupt     the interrupt pushes     inside the routine, after its 4 pushes
                            the return address
                                                      +----------------+
                                                      |  saved r25     | <- SP
                                                      |  saved r24     |
                           +-----------+              |  saved SREG    |
                           | ret addr  |              |  saved r16     |
   SP -> (free)   SP ->    | (2 bytes) |              |  ret addr, lo  |
                           +-----------+              |  ret addr, hi  |
                                                      +----------------+
                                       (a stack grows DOWN in memory)
```

### Reading a 16-bit counter the safe way

`ms` is two bytes, and the processor can read only one at a time. If the tick arrives *between* the two reads while the low byte is 255, the low byte becomes 0 and the high byte increases by one, and the main program has read an old low byte and a new high byte: a value wrong by 256.

```text
   ms = 0x00FF  ----tick---->  ms = 0x0100
   main program: reads lo = 0xFF (old value) ... the tick comes ... reads hi = 0x01 (new value)
   result 0x01FF = 511 ms: wrong by 256 (it should be 255 or 256)
```

So `ms_now` turns interrupts off for the two reads, and puts the flags back as they were (not `sei`: the caller may have had interrupts off):

<!-- listing: reaction.asm:72-81 -->
```gas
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
```

Does the timer really count milliseconds? The simulator can show the variable. `ms` is the first byte of SRAM, data address 0x100, and `simrun` can print memory at the end of a run:

<!-- run: ./sim/simrun reaction.elf --max 1000.5ms --dump 0x100 2 -->
```text
[       0.000 ms] LED B5 off
[      17.169 ms] tx "Reaction timer"
[      49.212 ms] tx "Press the button to start."
end: max time after 16008000 cycles
data 0100: e8 03
```

`e8 03` is 0x03E8 (the chip is **little-endian**, like the PC): **1000** ticks in 1000.5 ms. A test with one wrong constant in it (an `OCR1A` of 248 instead of 249) gives a different number, and `check_ch29.py` includes that as a control.

## 29.8 The program: a reaction timer

Put the pieces together. The program [`reaction.asm`](reaction.asm) does this: print a title; wait for a press (this also seeds a random number generator from the exact moment of the press, as a person's press time is the only unpredictable thing the board has); wait a random 1000 to 3047 ms while watching for a **too early** press; light the LED and start counting; wait for a press for at most 2 seconds; print the time.

```text
   press ----> [wait 1000..3047 ms, random] ----> LED on, ms0 = ms ----> press ----> print ms - ms0
     |                 |                                    |                |
     |                 +-- press here: "Too early!"         +-- 2000 ms with no press: "Too slow."
     +-- seeds the random number generator (TCNT1 and ms at the moment of the press)
```

Its parts, in the order they matter:

- **`rand16`**, a 16-bit **linear-feedback shift register**: shift right; if the bit that fell out was 1, exclusive-or the top byte with `0xB4` (the taps `0xB400`). It never reaches 0, and visits 65,535 values. Its state is two bytes of SRAM, `lfsr`.
- **`button_down`** returns 1 in `r24` if the button is pressed (`sbis PIND, BUTTON` skips the `inc` when the pin reads 1).
- **`wait_release`** waits for the button to go up and then 20 ms more. A real push-button **bounces**: the contact opens and closes many times in a millisecond or two, and a program that notices every change would count several presses.
- **`print_u16`** prints `r25:r24` in decimal: it subtracts 10000, 1000, 100, 10, and 1 (a table in flash, read with `lpm`) as often as it can, counting, and sends each digit; leading zeros are suppressed, the last digit is always sent.
- **`uart_puts`** sends a zero-terminated string from flash.

The main loop (`game` to `finish`) is about 75 lines; read it from the file. The result, in the simulator, for a player who presses at the start (100 ms) and then 3500 ms into the run:

<!-- run: ./sim/simrun reaction.elf --max 4s --press 100ms 30ms --press 3500ms 30ms -->
```text
[       0.000 ms] LED B5 off
[      17.169 ms] tx "Reaction timer"
[      49.212 ms] tx "Press the button to start."
[     100.000 ms] button D2 pressed
[     130.000 ms] button D2 released
[    3008.006 ms] LED B5 on
[    3500.000 ms] button D2 pressed
[    3500.003 ms] LED B5 off
[    3519.459 ms] tx "Reaction: 491 ms"
[    3530.000 ms] button D2 released
[    3579.904 ms] tx "Press the button to start."
end: max time after 64000001 cycles
```

Read it as a timeline. The LED lit at 3008.006 ms, the press came at 3500.000 ms, and the program said **491 ms**: the true gap is 491.994 ms, and the program counts whole millisecond ticks, so it is allowed to be off by one tick (the test allows 1 ms). The LED goes off **3 µs** after the press, 48 cycles; the program does not print until it has *stopped the clock and switched the LED off*. Printing takes 20 ms, so it is the last thing done, not the first: **measure first, report afterwards**.

A player who presses before the LED lights gets scolded, and the game starts again:

<!-- run: ./sim/simrun reaction.elf --max 1.5s --press 100ms 30ms --press 600ms 30ms -->
```text
[       0.000 ms] LED B5 off
[      17.169 ms] tx "Reaction timer"
[      49.212 ms] tx "Press the button to start."
[     100.000 ms] button D2 pressed
[     130.000 ms] button D2 released
[     600.000 ms] button D2 pressed
[     612.593 ms] tx "Too early!"
[     630.000 ms] button D2 released
[     679.904 ms] tx "Press the button to start."
end: max time after 24000000 cycles
```

How big is it?

<!-- expect: llvm-size reaction.elf | tail -1 | awk '{print $1}' => 638 -->
<!-- expect: llvm-size reaction.elf | tail -1 | awk '{print $3}' => 4 -->

**638** bytes of flash (of 32,768) and **4** bytes of SRAM (of 2,048): `ms` and `lfsr`. The delay before the LED depends on the press time: `check_ch29.py` presses the first button at six different moments and gets six different waits, between 1162 and 2941 ms.

## 29.9 What the tests can and cannot tell you

There are three ways to test a program like this, and each shows something different.

| | what it can do | what it cannot do |
|---|---|---|
| **simavr** (`sim/simrun`) | exact, repeatable time; press the button at any moment; send serial bytes; watch any pin; stop at the end; read memory and registers | it is a model, not the chip: it does not copy every electrical detail (it makes the pin 1 for you, so a missing pull-up goes unnoticed) |
| **QEMU** (`qemu-system-avr -machine arduino-uno`) | a second, independent model of the same chip: timers, interrupts, and the serial port work; real time | I found no way to press a button or read a pin from outside, so only the serial output is observable |
| **the board** | the truth: noise, bounce, the crystal, the USB chip | needs a board; you cannot stop the clock |

`check_ch29.py` uses simavr for everything that involves a pin or exact time and QEMU for the serial port and the timer interrupt: `ticks.asm` sends a dot for every 100 ms tick, and the test reads them over a socket and checks that they are about 100 ms apart in real time. What was **not** tested here: the program on a real board, the `avrdude` upload (it needs a board; the command is shown below and the tool is checked only for knowing the part and the programmer), and the effect of switch bounce, which the simulator does not produce (a pressed button changes cleanly). If you build one, the first thing to try is pressing the button hard and watching for a double count.

## 29.10 The same code from C

```c
ISR(TIMER1_COMPA_vect) { ms++; }
```

[`compare/ms_tick.c`](compare/ms_tick.c) holds the tick and `ms_now` in C. Compiled with `avr-gcc -mmcu=atmega328p -Os -S`, the function that reads the counter comes out as:

<!-- run: sed -n '/^ms_now:/,/^\tret/p' compare/ms_tick.s | grep -v '^/\*' | tr -s '\t ' ' ' -->
```text
ms_now:
.L__stack_usage = 0
 in r18,__SREG__
 ; 15 "compare/ms_tick.c" 1
 cli
 ; 0 "" 2
 lds r24,ms
 lds r25,ms+1
 out __SREG__,r18
 ret
```

It is the same five instructions as ours, in the same order, and it even picked the same register (`r18`) for the saved flags. The interrupt routine is where the compiler's help shows. In avr-gcc 14 the routine's name is `__vector_11` (the vector number, which is why the table is **numbered**), and the register saving is written as `__gcc_isr`, a macro the compiler uses to save the registers an interrupt routine needs:

<!-- run: sed -n '/^__vector_11:/,/^\treti/p' compare/ms_tick.s | grep -v '^/\*' | tr -s '\t ' ' ' -->
```text
__vector_11:
 __gcc_isr 1
 push r25
.L__stack_usage = 1 + __gcc_isr.n_pushed
 lds r24,ms
 lds r25,ms+1
 adiw r24,1
 sts ms+1,r25
 sts ms,r24
 pop r25
 __gcc_isr 2
 reti
 ```

Our hand-written routine pushes `r16`, `SREG`, `r24`, and `r25`, four registers; the compiler's saves `r25` itself and leaves `SREG` and the scratch registers to the `__gcc_isr` macro, which expands to whatever the routine needs. The vector table is not in this file: in a C program it comes from avr-libc's startup file, which puts a `jmp __vector_11` at entry 11 and a `jmp` to `main` after the reset. In assembly you write both, and that is why this chapter shows them.

## 29.11 Uploading

The Uno has a small program already in its flash, a **bootloader**, which listens on the serial port for a few moments after a reset and, if a computer is sending a program, writes it into the rest of the flash. `avrdude` is the computer's side of that conversation:

```console
$ avrdude -c arduino -p m328p -P /dev/ttyACM0 -b 115200 -U flash:w:reaction.hex:i
```

`-c arduino` is the **programmer** type (the bootloader's protocol), `-p m328p` the part, `-P` the serial port that appears when the board is plugged in, `-b` the speed, and `-U flash:w:FILE:i` means "write the file into flash, the file is Intel HEX". The Makefile has a target, `make upload-reaction PORT=/dev/ttyACM0`. **This was not run for this chapter, because it needs a board.** What was checked is that your `avrdude` knows both names (it lists `m328p = ATmega328P` as a part and `arduino = Arduino for bootloader using STK500 v1 protocol` as a programmer):

<!-- expect: avrdude -p ? 2>&1 | grep -w m328p | head -1 | tr -s ' ' => m328p = ATmega328P -->
<!-- expect: avrdude -c ? 2>&1 | grep -w arduino | head -1 | tr -s ' ' => arduino = Arduino for bootloader using STK500 v1 protocol -->

(`avrdude -p ?` lists the parts, `avrdude -c ?` the programmers.) When the program is uploaded, open the serial port at 9600 baud with any terminal (`screen /dev/ttyACM0 9600`) and press the button wired between pin 2 and GND.

> **Look it up.** The [avrdude manual](https://avrdudes.github.io/avrdude/) explains `-c`, `-p`, `-P`, `-b`, and `-U`. The Uno's bootloader is open source (Optiboot); find out why uploading resets the board (the serial line's DTR signal is wired to the chip's reset pin through a capacitor).

## 29.12 The bug: the vector that was one slot off

There is a broken program for this chapter, [`debugging/broken/29-vector-off-by-one/`](../../debugging/broken/29-vector-off-by-one/). Run it in the simulator and you get only the first letter of the title, over and over, and nothing else. No error message, no crash; `make run` shows it. Where would you start? The solution explains which clue to follow: the title is sent a letter at a time, so something is **starting the program over** about once a millisecond, and the only thing that happens once a millisecond is Timer 1's compare match. After that, it is a matter of reading the table at the start of flash. See [`debugging/solutions/29-vector-off-by-one/`](../../debugging/solutions/29-vector-off-by-one/) after you have tried.

## 29.13 Guided exercises

Solutions are in [`exercises/solutions/ch29/`](../../exercises/solutions/ch29/), with `check_ch29.py` to run them.

1. **A timer instead of a delay loop.** Make the LED blink at 1 Hz (on 500 ms, off 500 ms) from the Timer 1 interrupt, with a main program that only sits in a loop. Which `TCCR1B` clock select and which `OCR1A` give exactly 0.5 s? Why can the routine be a single instruction and need no saving of registers? (Hint: §29.5.)
2. **Echo.** Send back every byte that arrives on the serial port. Use `RXEN0` and the `RXC0` flag in `UCSR0A`, and read `UDR0` to take the byte. Test it in the simulator with `--send`, and in QEMU.
3. **A different pin.** Move the LED to Uno pin 8 and the button to pin 3 without editing `reaction.asm`: assemble with `--defsym LED=0 --defsym BUTTON=3`. Which port and bit are they? (§29.1's diagram.) What would you have to change to put the LED on `A0`?
4. **Count cycles.** Predict, from the manual's cycle counts, how long the delay loop takes for a counter of 1000 (the instruction `rcall delay`, the loop, and the return), and then run it: `ex4-cycles.asm` ends with `cli` and `sleep`, and `simrun` prints the cycles. How many are spent before the program's first instruction?
5. **A table in flash.** Print the squares 0, 1, 4, ..., 81 from a table of bytes kept in flash. Why does `lds` not work for it, and what is the address in `Z`?

## 29.14 Independent challenge

**Morse code.** Make the LED send **SOS** in Morse code, once, and stop. Take a *unit* to be 100 ms: a dot is 1 unit on, a dash 3 units on, the gap inside a letter is 1 unit off, the gap between letters is 3 units off. The timing must come from the timer, not from a loop of instructions, and the errors must not add up: measure each wait from the end of the last. Check your edge times against a table you compute by hand. (The solution has the edges as a list of durations in a table in flash, and a model in the check script.)

## 29.15 Broken program

See §29.12 and [`debugging/broken/29-vector-off-by-one/`](../../debugging/broken/29-vector-off-by-one/). Write down the root cause in one sentence, and how you would have been told about it by the assembler if you had written the table with the checking `vector` macro.

## 29.16 Documentation exercise

All five questions are answered from the datasheet, the instruction manual, or the board's documentation; the answers are in [`doc-answers.md`](../../exercises/solutions/ch29/doc-answers.md), and `check_ch29.py` re-checks the ones a program can check.

1. In the USART chapter, find the UBRR value for 115200 baud at 16 MHz, with and without `U2X0`, and the error of each.
2. In the Timer/Counter1 chapter, find the value of `CS12:CS10` for each prescaler. With `OCR1A = 9999` in CTC mode, what is the period for each?
3. In the instruction manual, find the cycle counts of `nop`, `ldi`, `lds`, `lpm`, `sbi`, `push`, `rcall`, `ret`, `jmp`, and `brne` (both cases). Which of them would you have guessed wrong?
4. Which vector number and flash address does `INT0` have? Where does the program counter go when the chip is reset?
5. Which port bit is the Uno's "L" LED? Which pins carry the USB serial port?

## 29.17 Summary

- An **AVR** is an 8-bit microcontroller with **no operating system**: flash holds the program, SRAM the variables and the stack, and the **registers** (r0 to r31, then the I/O registers) are part of the data space. Flash is read with `lpm`, not `lds`.
- **Peripherals** are registers. `DDRx` sets pin directions, `PORTx` the output (or the pull-up), `PINx` reads the pin (and a 1 written to it toggles the output). A push-button to ground with the pull-up on reads **0 when pressed**.
- The **USART** sends a byte when you write `UDR0`; wait for `UDRE0` first. **Timer 1** in CTC mode with `OCR1A = 249` and a prescaler of 64 makes a **1 ms tick**.
- An **interrupt** jumps through the **vector table** at flash address 0, where entry *n* is at word 2*n*. A routine must save every register and `SREG`, and end with `reti`. A 16-bit counter shared with an interrupt must be read with interrupts off.
- Assemble with `llvm-mc -triple=avr -mcpu=atmega328p`, link with `ld.lld` and a linker script, write Intel HEX with `llvm-objcopy`, upload with `avrdude` (not tested here: it needs a board).
- Test physical programs in a **simulator** that you can script: exact time, pressed buttons, serial bytes. Know what the model leaves out.

## 29.18 Transfer: other languages

The only language checked for this chapter is **C**, with **avr-gcc 14.3** (package `gcc-avr`, with `avr-libc`): [`compare/ms_tick.c`](compare/ms_tick.c) compiled with `-Os -S`. The comparison of §29.10 shows what carries over from assembly to C and what does not.

- `ISR(TIMER1_COMPA_vect)` is the name of the routine (`__vector_11`); the compiler and `avr-libc`'s startup code place it in the vector table and set up the stack. In assembly you do both.
- A variable shared with an interrupt must be `volatile`, or the compiler may keep it in a register and never see the interrupt change it. In assembly there is no such problem: every access is the `lds` you wrote.
- Reading a 16-bit `volatile` that an interrupt changes needs the same care as in §29.7. avr-libc offers the `ATOMIC_BLOCK` macro to do what `ms_now` does by hand.
- The names `DDRB`, `PORTB`, `TIMSK1`, `OCR1A`, and `OCIE1A` are the datasheet's names in both: `avr.inc` and `<avr/io.h>` agree, which `check_ch29.py` verifies.

Other languages can target AVR chips, some of them with limited support; none was checked for this chapter, so none is described.
