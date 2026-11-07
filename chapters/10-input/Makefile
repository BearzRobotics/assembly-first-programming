PROGS := readline number convert
LIB := ../../projects/ose-character-manager/lib

all: $(PROGS)

%: %.o
	ld -o $@ $<

%.o: %.asm $(LIB)/io.inc
	llvm-mc -filetype=obj -triple=x86_64-linux-gnu -g -I $(LIB)/ -o $@ $<

clean:
	rm -f $(PROGS) $(PROGS:%=%.o)

.PHONY: all clean

# Test: feed convert.in to ./convert and compare with convert.expected (checked against Python's hex() and int()).
test: convert
	@./convert < convert.in | diff -u convert.expected - && echo "pass  convert"

.PHONY: test
