PROGS := broken
LIB := ../../../projects/ose-character-manager/lib

all: $(PROGS)

%: %.o
	ld -o $@ $<

%.o: %.asm $(LIB)/io.inc $(LIB)/heap.inc $(LIB)/heap_functions.inc
	nasm -f elf64 -g -F dwarf -I $(LIB)/ -o $@ $<

clean:
	rm -f $(PROGS) $(PROGS:%=%.o)

.PHONY: all clean
