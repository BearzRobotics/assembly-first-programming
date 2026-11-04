all: fixed

fixed: fixed.o
	ld -o fixed fixed.o

fixed.o: fixed.asm
	nasm -f elf64 -g -F dwarf -o fixed.o fixed.asm

clean:
	rm -f fixed fixed.o

.PHONY: all clean
