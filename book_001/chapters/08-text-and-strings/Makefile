PROGS := strings upper utf8 itoa blocks ansi

all: $(PROGS)

%: %.o
	ld -o $@ $<

%.o: %.asm
	llvm-mc -filetype=obj -triple=x86_64-linux-gnu -g -o $@ $<

# The debugger session quoted in section 8.2, run in batch mode; the prose test reads its output.
lldb.out: strings
	lldb -b -o 'x/8xb &zstr' -o 'x/8xb &pstr' ./strings > $@ 2>&1

clean:
	rm -f $(PROGS) $(PROGS:%=%.o) lldb.out

.PHONY: all clean

# Test: compare ./blocks with the output recorded in blocks.expected (checked by eye and against Python: see the chapter).
test: blocks
	@./blocks | diff -u blocks.expected - && echo "pass  blocks"
	@$(MAKE) -s prose

.PHONY: test

# Test the prose: the listings, outputs and numbers quoted in README.md must match what the code does.
prose: all
	cd ../../.. && python3 -I tools/check_prose.py chapters/08-text-and-strings
	@$(MAKE) -s -C ../../projects/ose-character-manager/ch08-sheet clean

.PHONY: prose
