PROGS := strings upper utf8 itoa blocks ansi

all: $(PROGS)

%: %.o
	ld -o $@ $<

%.o: %.asm
	llvm-mc -filetype=obj -triple=x86_64-linux-gnu -g -o $@ $<

clean:
	rm -f $(PROGS) $(PROGS:%=%.o)

.PHONY: all clean

# Test: compare ./blocks with the output recorded in blocks.expected (checked by eye and against Python: see the chapter).
test: blocks
	@./blocks | diff -u blocks.expected - && echo "pass  blocks"

.PHONY: test
