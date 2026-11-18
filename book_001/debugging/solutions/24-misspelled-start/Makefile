all: fixed

fixed: fixed.o
	ld -o fixed fixed.o

fixed.o: fixed.asm
	llvm-mc -filetype=obj -triple=x86_64-linux-gnu -g -o fixed.o fixed.asm

clean:
	rm -f fixed fixed.o

.PHONY: all clean
