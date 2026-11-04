PROGS := stack functions recursion

all: $(PROGS)

%: %.o
	ld -o $@ $<

%.o: %.asm
	nasm -f elf64 -g -F dwarf -o $@ $<

clean:
	rm -f $(PROGS) $(PROGS:%=%.o)

.PHONY: all clean
