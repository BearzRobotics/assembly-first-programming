all: fixed

fixed: fixed.o
	ld -o fixed fixed.o

fixed.o: fixed.asm
	nasm -f elf64 -g -F dwarf -o fixed.o fixed.asm

run: fixed
	./fixed

clean:
	rm -f fixed fixed.o

.PHONY: all run clean
