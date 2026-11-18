PROGS := sumloop

all: $(PROGS)

%: %.o
	ld -o $@ $<

%.o: %.asm
	llvm-mc -filetype=obj -triple=x86_64-linux-gnu -g -o $@ $<

# The debugger session quoted in section 6.2, run in batch mode; the prose test reads its output.
lldb.out: sumloop
	lldb -b -o 'breakpoint set -f sumloop.asm -l 15' -o 'run' -o 'register read rax rcx' -o 'c' -o 'register read rax rcx' -o 'c' -o 'register read rax rcx' ./sumloop > $@ 2>&1

clean:
	rm -f $(PROGS) $(PROGS:%=%.o) lldb.out

.PHONY: all clean

# Test the prose: the listings, outputs and numbers quoted in README.md must match what the code does.
prose: all
	cd ../../.. && python3 -I tools/check_prose.py chapters/06-loops
	@$(MAKE) -s -C ../../projects/ose-character-manager/ch06-menu clean

.PHONY: prose
