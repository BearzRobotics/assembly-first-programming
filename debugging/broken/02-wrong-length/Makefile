all: broken

broken: broken.o
	ld -o broken broken.o

broken.o: broken.asm
	llvm-mc -filetype=obj -triple=x86_64-linux-gnu -g -o broken.o broken.asm

run: broken
	./broken

clean:
	rm -f broken broken.o

.PHONY: all run clean
