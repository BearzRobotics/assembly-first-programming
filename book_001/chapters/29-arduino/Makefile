# Chapter 29: programs for the Arduino Uno R3 (ATmega328P, an 8-bit AVR).
#   llvm-mc          assembles for the AVR target (-triple=avr -mcpu=atmega328p); the object is ELF for an AVR
#   ld.lld           links it: link.ld puts the code at flash address 0 and the SRAM at the data-space address 0x800100
#   llvm-objcopy     writes the .hex file that avrdude would upload
#   sim/simrun       a small program on top of libsimavr (the simavr library): runs a firmware with a scripted outside world
# Needs: llvm (llvm-mc, llvm-objcopy, llvm-size), lld, and for the simulator libsimavr-dev (Debian/Ubuntu: sudo apt install lld libsimavr-dev).
# Tests also use qemu-system-avr (package qemu-system-misc); the comparison with C uses avr-gcc (package gcc-avr) and avrdude.
AS := llvm-mc -filetype=obj -triple=avr -mcpu=atmega328p -g -I .
PROGS := blink hello ticks reaction
SIMAVR_INC ?= $(firstword $(wildcard /usr/include/simavr /usr/local/include/simavr))
SIMAVR_LIB ?= -l:libsimavr.so.2

all: $(PROGS:%=%.elf) $(PROGS:%=%.hex) sim/simrun

%.o: %.asm avr.inc
	$(AS) -o $@ $<

%.elf: %.o link.ld
	ld.lld --image-base=0 -T link.ld -e __vectors -o $@ $<

%.hex: %.elf
	llvm-objcopy -O ihex $< $@

%.bin: %.elf
	llvm-objcopy -O binary $< $@

sim/simrun: sim/simrun.c
	@test -n "$(SIMAVR_INC)" || { echo "sim/simrun needs the simavr headers: sudo apt install libsimavr-dev (or set SIMAVR_INC=/path/to/include/simavr)"; exit 1; }
	gcc -O2 -Wall -Wextra -I$(SIMAVR_INC) -o $@ $< $(SIMAVR_LIB) -lm

# The same idea in C, compiled by avr-gcc: what the compiler makes of a timer interrupt (section 29.10).
compare/ms_tick.s: compare/ms_tick.c
	avr-gcc -mmcu=atmega328p -Os -S -o $@ $<

# Look inside: sizes, the disassembly with the cycle-relevant instructions, the interrupt vector table.
show: reaction.elf
	@llvm-size reaction.elf
	@llvm-objdump -d --mcpu=atmega328p reaction.elf | sed -n '/<__vectors>/,/<unexpected>/p' | head -16

# Upload to a real board (NOT tested here: it needs a board). The Uno's bootloader speaks the "arduino" protocol at 115200 baud.
upload-%: %.hex
	avrdude -c arduino -p m328p -P $(PORT) -b 115200 -U flash:w:$<:i

clean:
	rm -f *.o *.elf *.hex *.bin sim/simrun compare/*.s

test: all compare/ms_tick.s
	@python3 -I check_ch29.py
	@$(MAKE) --no-print-directory prose
.PHONY: all clean show test prose
.PRECIOUS: %.o

# The prose tests: the sizes, outputs and numbers quoted in README.md are checked here (tools/check_prose.py).
prose: all compare/ms_tick.s
	@python3 -I ../../../tools/check_prose.py chapters/29-arduino
