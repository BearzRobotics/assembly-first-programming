PROGS := scores wide

all: $(PROGS)

%: %.o
	ld -o $@ $<

%.o: %.asm
	llvm-mc -filetype=obj -triple=x86_64-linux-gnu -g -o $@ $<

clean:
	rm -f $(PROGS) $(PROGS:%=%.o)

.PHONY: all clean

# Test: wide checks itself and exits 0 when every value is right.
test: wide
	@./wide && echo "pass  wide (all 13 checks)"

.PHONY: test
