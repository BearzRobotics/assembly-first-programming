PROGS := deposit crash trap

all: $(PROGS)

%: %.o
	ld -o $@ $<

%.o: %.asm
	llvm-mc -filetype=obj -triple=x86_64-linux-gnu -g -o $@ $<

clean:
	rm -f $(PROGS) $(PROGS:%=%.o) core core.*

# Tests: the three programs behave as described, the watchpoint and the core file can be used, and shrink.py
# reduces a 400-line failing input for the broken ring of Chapter 15 to 4 lines. (Needs lldb.)
test: all
	@python3 -I check_debug.py
	@$(MAKE) --no-print-directory prose

.PHONY: all clean test

# The prose tests: outputs and numbers quoted in README.md are checked against the programs (tools/check_prose.py). Needs lldb.
prose: all
	@python3 -I ../../../tools/check_prose.py chapters/22-debugging

.PHONY: prose
