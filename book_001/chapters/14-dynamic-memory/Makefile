PROGS := heap_test brk_demo after_free growth_by_one growth_doubling
LIB := ../../projects/ose-character-manager/lib
LLMC := llvm-mc -filetype=obj -triple=x86_64-linux-gnu -g -I $(LIB)/

all: $(PROGS)

%: %.o
	ld -o $@ $<

heap_test.o: heap_test.asm $(LIB)/io.inc $(LIB)/heap.inc $(LIB)/heap_functions.inc
	$(LLMC) -o $@ $<

brk_demo.o: brk_demo.asm $(LIB)/io.inc
	$(LLMC) -o $@ $<

after_free.o: after_free.asm $(LIB)/io.inc $(LIB)/heap.inc $(LIB)/heap_functions.inc
	$(LLMC) -o $@ $<

# One source file, two programs: -DSTRATEGY chooses how the array grows. Override the size with  make N=20000
N ?= 1000
growth_by_one.o: growth.asm $(LIB)/io.inc $(LIB)/heap.inc $(LIB)/heap_functions.inc
	$(LLMC) --defsym N=$(N) --defsym STRATEGY=0 -o $@ $<
growth_doubling.o: growth.asm $(LIB)/io.inc $(LIB)/heap.inc $(LIB)/heap_functions.inc
	$(LLMC) --defsym N=$(N) --defsym STRATEGY=1 -o $@ $<

clean:
	rm -f $(PROGS) $(PROGS:%=%.o)

.PHONY: all clean prose

# The prose is tested: listings, outputs and quoted numbers in README.md must be what the code does.
STAGE := ../../projects/ose-character-manager/ch14-heap
prose: all
	@$(MAKE) -s -C $(STAGE) >/dev/null
	@python3 -I ../../../tools/check_prose.py chapters/14-dynamic-memory; rc=$$?; $(MAKE) -s -C $(STAGE) clean; exit $$rc
