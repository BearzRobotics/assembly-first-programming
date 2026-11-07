PROGS := algos
LIB := ../../projects/ose-character-manager/lib

all: $(PROGS)

%: %.o
	ld -o $@ $<

%.o: %.asm $(LIB)/io.inc
	llvm-mc -filetype=obj -triple=x86_64-linux-gnu -g -I $(LIB)/ -o $@ $<

clean:
	rm -f $(PROGS) $(PROGS:%=%.o)

# The check: an independent model written in Python must print exactly what the assembly program prints.
test: algos
	@./algos > /tmp/algos.actual; python3 -I model.py > /tmp/algos.model; \
	if diff -u /tmp/algos.model /tmp/algos.actual; then echo "pass  assembly output equals the Python model"; \
	else echo "FAIL"; exit 1; fi; \
	diff -u expected.out /tmp/algos.actual && echo "pass  expected.out"

.PHONY: all clean test
