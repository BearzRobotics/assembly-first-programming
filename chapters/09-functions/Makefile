PROGS := stack functions recursion

all: $(PROGS)

%: %.o
	ld -o $@ $<

%.o: %.asm
	llvm-mc -filetype=obj -triple=x86_64-linux-gnu -g -o $@ $<

clean:
	rm -f $(PROGS) $(PROGS:%=%.o)

.PHONY: all clean
