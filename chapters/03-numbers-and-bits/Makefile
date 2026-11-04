all: bits

bits: bits.o
	ld -o bits bits.o

bits.o: bits.asm
	nasm -f elf64 -g -F dwarf -o bits.o bits.asm

run: bits
	./bits

clean:
	rm -f bits bits.o

.PHONY: all run clean
