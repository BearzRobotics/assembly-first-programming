all: trace

trace: trace.o
	ld -o trace trace.o

trace.o: trace.asm
	llvm-mc -filetype=obj -triple=x86_64-linux-gnu -g -o trace.o trace.asm

clean:
	rm -f trace trace.o

.PHONY: all clean
