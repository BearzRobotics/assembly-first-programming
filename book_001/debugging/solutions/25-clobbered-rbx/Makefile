all: report

report: main.c count.o
	clang -O2 -g -o report main.c count.o

%.o: %.asm
	llvm-mc -filetype=obj -triple=x86_64-linux-gnu -g -o $@ $<

clean:
	rm -f report *.o

.PHONY: all clean
