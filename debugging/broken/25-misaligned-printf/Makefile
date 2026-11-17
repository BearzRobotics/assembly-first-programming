all: average

average: average.o
	clang -o average average.o

%.o: %.asm
	llvm-mc -filetype=obj -triple=x86_64-linux-gnu -g -o $@ $<

clean:
	rm -f average *.o

.PHONY: all clean
