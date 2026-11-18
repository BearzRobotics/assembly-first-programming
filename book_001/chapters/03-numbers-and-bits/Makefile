all: bits

bits: bits.o
	ld -o bits bits.o

bits.o: bits.asm
	llvm-mc -filetype=obj -triple=x86_64-linux-gnu -g -o bits.o bits.asm

run: bits
	./bits

# The debugger session quoted in section 3.4 and 3.5, run in batch mode; the prose test reads its output.
lldb.out: bits
	lldb -b -o 'process launch --stop-at-entry' -o 'si' -o 'si' -o 'p/t $$rax' -o 'p/t $$rbx' -o 'si' -o 'p/d $$al' -o 'register read rflags' -o 'si' -o 'p/x $$rcx' -o 'p/u $$rcx' -o 'p/d $$rcx' -o 'si' -o 'x/4xb &word32' -o 'x/xw &word32' -o 'si' -o 'si' -o 'p/d $$sil' -o 'p/u $$sil' ./bits > $@ 2>&1

clean:
	rm -f bits bits.o lldb.out

.PHONY: all run clean

# Test the prose: the listings, outputs and numbers quoted in README.md must match what the code does.
prose: all
	cd ../../.. && python3 -I tools/check_prose.py chapters/03-numbers-and-bits

.PHONY: prose
