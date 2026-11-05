all: greeter

greeter: main.o greet.o
	ld -o greeter main.o greet.o

%.o: %.asm
	nasm -f elf64 -g -F dwarf -o $@ $<

clean:
	rm -f greeter *.o

.PHONY: all clean
