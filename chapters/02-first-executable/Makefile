all: hello

hello: hello.o
	ld -o hello hello.o

hello.o: hello.asm
	nasm -f elf64 -g -F dwarf -o hello.o hello.asm

run: hello
	./hello

clean:
	rm -f hello hello.o

.PHONY: all run clean
