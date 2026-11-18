PROGS := random bias histogram uniform_test
LIB := ../../projects/ose-character-manager/lib

all: $(PROGS)

%: %.o
	ld -o $@ $<

%.o: %.asm $(LIB)/io.inc $(LIB)/random.inc
	llvm-mc -filetype=obj -triple=x86_64-linux-gnu -g -I $(LIB)/ -o $@ $<

clean:
	rm -f $(PROGS) $(PROGS:%=%.o)

.PHONY: all clean prose

# The prose is tested: listings, outputs and quoted numbers in README.md must be what the code does.
STAGE := ../../projects/ose-character-manager/checkpoint-c
prose: all
	@$(MAKE) -s -C $(STAGE) >/dev/null
	@python3 -I ../../../tools/check_prose.py chapters/11-random; rc=$$?; $(MAKE) -s -C $(STAGE) clean; exit $$rc
