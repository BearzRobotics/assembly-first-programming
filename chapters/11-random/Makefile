PROGS := random bias histogram uniform_test
LIB := ../../projects/ose-character-manager/lib

all: $(PROGS)

%: %.o
	ld -o $@ $<

%.o: %.asm $(LIB)/io.inc $(LIB)/random.inc
	nasm -f elf64 -g -F dwarf -I $(LIB)/ -o $@ $<

clean:
	rm -f $(PROGS) $(PROGS:%=%.o)

.PHONY: all clean
