PROGS := cmpdemo logic shifts

all: $(PROGS)

%: %.o
	ld -o $@ $<

%.o: %.asm
	llvm-mc -filetype=obj -triple=x86_64-linux-gnu -g -o $@ $<

clean:
	rm -f $(PROGS) $(PROGS:%=%.o)

.PHONY: all clean

# Test: shifts checks itself and exits 0 when every value is right.
test: shifts
	@./shifts && echo "pass  shifts (all 17 checks)"

.PHONY: test
