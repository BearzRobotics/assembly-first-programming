all: trace

trace: trace.o
	ld -o trace trace.o

trace.o: trace.asm
	llvm-mc -filetype=obj -triple=x86_64-linux-gnu -g -o trace.o trace.asm

clean:
	rm -f trace trace.o

.PHONY: all clean

# Test the prose: the listings, outputs and numbers quoted in README.md must match what the code does.
prose: all
	cd ../../.. && python3 -I tools/check_prose.py chapters/01-what-is-a-program

.PHONY: prose
