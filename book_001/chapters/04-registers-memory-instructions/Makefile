PROGS := scores wide

all: $(PROGS)

%: %.o
	ld -o $@ $<

%.o: %.asm
	llvm-mc -filetype=obj -triple=x86_64-linux-gnu -g -o $@ $<

# The debugger session quoted in section 4.5, run in batch mode; the prose test reads its output.
lldb.out: scores
	lldb -b -o 'breakpoint set -f scores.asm -l 25' -o 'run' -o 'p/d $$eax' -o 'si' -o 'si' -o 'si' -o 'p/d $$eax' -o 'p/d $$edx' ./scores > $@ 2>&1

clean:
	rm -f $(PROGS) $(PROGS:%=%.o) lldb.out

.PHONY: all clean

# Test: wide checks itself and exits 0 when every value is right.
test: wide
	@./wide && echo "pass  wide (all 13 checks)"
	@$(MAKE) -s prose

.PHONY: test

# Test the prose: the listings, outputs and numbers quoted in README.md must match what the code does.
prose: all
	cd ../../.. && python3 -I tools/check_prose.py chapters/04-registers-memory-instructions
	@$(MAKE) -s -C ../../projects/ose-character-manager/checkpoint-a clean

.PHONY: prose
