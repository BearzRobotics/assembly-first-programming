PROGS := readline number convert args
LIB := ../../projects/ose-character-manager/lib

all: $(PROGS)

%: %.o
	ld -o $@ $<

%.o: %.asm $(LIB)/io.inc
	llvm-mc -filetype=obj -triple=x86_64-linux-gnu -g -I $(LIB)/ -o $@ $<

clean:
	rm -f $(PROGS) $(PROGS:%=%.o)

.PHONY: all clean prose

# Test: feed convert.in to ./convert and compare with convert.expected (checked against Python's hex() and int()).
test: convert args
	@./convert < convert.in | diff -u convert.expected - && echo "pass  convert"
	@env -i A=1 B=2 C=3 ./args one "two words" three | diff -u args.expected - && echo "pass  args"
	@$(MAKE) --no-print-directory prose

.PHONY: test

# The prose is tested: listings, outputs and quoted numbers in README.md must be what the code does.
STAGE := ../../projects/ose-character-manager/checkpoint-b
prose: all
	@$(MAKE) -s -C $(STAGE) >/dev/null
	@python3 -I ../../../tools/check_prose.py chapters/10-input; rc=$$?; $(MAKE) -s -C $(STAGE) clean; exit $$rc
