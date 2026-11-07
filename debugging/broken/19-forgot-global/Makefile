all: greeter

greeter: main.o greet.o
	ld -o greeter main.o greet.o

%.o: %.asm
	llvm-mc -filetype=obj -triple=x86_64-linux-gnu -g -o $@ $<

clean:
	rm -f greeter *.o

.PHONY: all clean
