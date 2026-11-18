PROGS := arrays

all: $(PROGS)

%: %.o
	ld -o $@ $<

%.o: %.asm
	llvm-mc -filetype=obj -triple=x86_64-linux-gnu -g -o $@ $<

# The debugger session quoted in section 7.4, run in batch mode; the prose test reads its output.
lldb.out: arrays
	lldb -b -o 'breakpoint set -f arrays.asm -l 26' -o 'run' -o 'p/d $$eax' -o 'p/d $$rbx' -o 'x/3xb &bytes' -o 'x/3dh &words' -o 'x/3dw &dwords' -o 'x/3dg &qwords' ./arrays > $@ 2>&1

clean:
	rm -f $(PROGS) $(PROGS:%=%.o) lldb.out

.PHONY: all clean

# Test the prose: the listings, outputs and numbers quoted in README.md must match what the code does.
prose: all
	cd ../../.. && python3 -I tools/check_prose.py chapters/07-arrays
	@$(MAKE) -s -C ../../projects/ose-character-manager/ch07-abilities clean

.PHONY: prose
