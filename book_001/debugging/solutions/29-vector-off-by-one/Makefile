# Chapter 29, fixed program.  Build with:  make     Run it in the simulator:  make run
CH := ../../../chapters/29-arduino
AS := llvm-mc -filetype=obj -triple=avr -mcpu=atmega328p -g -I $(CH)

all: fixed.elf

%.o: %.asm
	$(AS) -o $@ $<

%.elf: %.o
	ld.lld --image-base=0 -T $(CH)/link.ld -e __vectors -o $@ $<

# needs the simulator of Chapter 29:  make -C ../../../chapters/29-arduino sim/simrun
run: fixed.elf
	$(CH)/sim/simrun fixed.elf --max 200ms

clean:
	rm -f *.o *.elf

.PHONY: all run clean
