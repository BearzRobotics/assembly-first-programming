all: bits

bits: bits.o
	ld -o bits bits.o

bits.o: bits.asm
	llvm-mc -filetype=obj -triple=x86_64-linux-gnu -g -o bits.o bits.asm

run: bits
	./bits

clean:
	rm -f bits bits.o

.PHONY: all run clean
