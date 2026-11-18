PROGS := stack functions recursion

all: $(PROGS)

%: %.o
	ld -o $@ $<

%.o: %.asm
	llvm-mc -filetype=obj -triple=x86_64-linux-gnu -g -o $@ $<

clean:
	rm -f $(PROGS) $(PROGS:%=%.o)

.PHONY: all clean prose

# The prose is tested: listings, outputs and quoted numbers in README.md must be what the code does.
prose: all
	python3 -I ../../../tools/check_prose.py chapters/09-functions
