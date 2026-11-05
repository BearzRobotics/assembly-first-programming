LIB := ../lib
NASM := nasm -f elf64 -g -F dwarf -I $(LIB)/
OBJS := character.o io.o random.o

# The program is LINKED from three object files, each assembled separately.
character: $(OBJS)
	ld -o character $(OBJS)

character.o: character.asm $(LIB)/macros.inc $(LIB)/character.inc
	$(NASM) -o $@ $<

io.o: $(LIB)/io.asm $(LIB)/io_functions.inc
	$(NASM) -o $@ $<

random.o: $(LIB)/random.asm $(LIB)/random_functions.inc
	$(NASM) -o $@ $<

clean:
	rm -f character $(OBJS)

# Tests: run ./character with each tests/NAME.in on standard input and compare the output with tests/NAME.out.
test: character
	@fail=0; for in in tests/*.in; do \
	  out=$${in%.in}.out; \
	  if ./character < $$in | diff -u $$out - > /tmp/diff.$$$$ ; then echo "pass  $$in"; \
	  else echo "FAIL  $$in"; cat /tmp/diff.$$$$; fail=1; fi; \
	done; rm -f /tmp/diff.$$$$; \
	echo "--- dice sanity check"; ./tests/check_ranges.sh || fail=1; exit $$fail

.PHONY: clean test
