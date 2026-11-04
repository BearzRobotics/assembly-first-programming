all: trace

trace: trace.o
	ld -o trace trace.o

trace.o: trace.asm
	nasm -f elf64 -g -F dwarf -o trace.o trace.asm

clean:
	rm -f trace trace.o

.PHONY: all clean
