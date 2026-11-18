PROGS := cmpdemo logic shifts

all: $(PROGS)

%: %.o
	ld -o $@ $<

%.o: %.asm
	llvm-mc -filetype=obj -triple=x86_64-linux-gnu -g -o $@ $<

# The debugger session quoted in section 5.4, run in batch mode; the prose test reads its output.
lldb.out: cmpdemo
	lldb -b -o 'breakpoint set -f cmpdemo.asm -l 15' -o 'run' -o 'register read rflags' -o 'si' -o 'register read rflags' ./cmpdemo > $@ 2>&1

clean:
	rm -f $(PROGS) $(PROGS:%=%.o) lldb.out

.PHONY: all clean

# Test: shifts checks itself and exits 0 when every value is right.
test: shifts
	@./shifts && echo "pass  shifts (all 17 checks)"
	@$(MAKE) -s prose

.PHONY: test

# Test the prose: the listings, outputs and numbers quoted in README.md must match what the code does.
prose: all
	cd ../../.. && python3 -I tools/check_prose.py chapters/05-decisions-and-flags
	@$(MAKE) -s -C ../../projects/ose-character-manager/ch05-modifier clean

.PHONY: prose
