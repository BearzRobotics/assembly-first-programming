all: broken

broken: broken.o
	ld -o broken broken.o

broken.o: broken.asm
	nasm -f elf64 -g -F dwarf -o broken.o broken.asm

run: broken
	./broken

clean:
	rm -f broken broken.o

.PHONY: all run clean
