all: fixed

fixed: fixed.o
	ld -o fixed fixed.o

fixed.o: fixed.asm
	llvm-mc -filetype=obj -triple=x86_64-linux-gnu -g -o fixed.o fixed.asm

run: fixed
	./fixed

clean:
	rm -f fixed fixed.o

.PHONY: all run clean
