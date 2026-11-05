PROGS := heap_test brk_demo after_free growth_by_one growth_doubling
LIB := ../../projects/ose-character-manager/lib
NASM := nasm -f elf64 -g -F dwarf -I $(LIB)/

all: $(PROGS)

%: %.o
	ld -o $@ $<

heap_test.o: heap_test.asm $(LIB)/io.inc $(LIB)/heap.inc $(LIB)/heap_functions.inc
	$(NASM) -o $@ $<

brk_demo.o: brk_demo.asm $(LIB)/io.inc
	$(NASM) -o $@ $<

after_free.o: after_free.asm $(LIB)/io.inc $(LIB)/heap.inc $(LIB)/heap_functions.inc
	$(NASM) -o $@ $<

# One source file, two programs: -DSTRATEGY chooses how the array grows. Override the size with  make N=20000
N ?= 1000
growth_by_one.o: growth.asm $(LIB)/io.inc $(LIB)/heap.inc $(LIB)/heap_functions.inc
	$(NASM) -DN=$(N) -DSTRATEGY=0 -o $@ $<
growth_doubling.o: growth.asm $(LIB)/io.inc $(LIB)/heap.inc $(LIB)/heap_functions.inc
	$(NASM) -DN=$(N) -DSTRATEGY=1 -o $@ $<

clean:
	rm -f $(PROGS) $(PROGS:%=%.o)

.PHONY: all clean
