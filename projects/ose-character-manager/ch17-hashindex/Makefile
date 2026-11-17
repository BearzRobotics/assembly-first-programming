PROGS := character party_test
LIB := ../lib

all: $(PROGS)

%: %.o
	ld -o $@ $<

DEPS := $(LIB)/io.inc $(LIB)/random.inc $(LIB)/character.inc $(LIB)/heap.inc $(LIB)/heap_functions.inc $(LIB)/vec.inc $(LIB)/vec_functions.inc $(LIB)/party.inc $(LIB)/party_functions.inc $(LIB)/hash.inc $(LIB)/hash_functions.inc index.inc

character.o: character.asm $(DEPS)
	llvm-mc -filetype=obj -triple=x86_64-linux-gnu -g -I $(LIB)/ -I . -o $@ $<
party_test.o: party_test.asm $(DEPS)
	llvm-mc -filetype=obj -triple=x86_64-linux-gnu -g -I $(LIB)/ -I . -o $@ $<

# The control: the same program with one deliberate mistake, which the fuzz test below must reject.
character_indexbug.o: character.asm $(DEPS)
	llvm-mc -filetype=obj -triple=x86_64-linux-gnu -g -I $(LIB)/ -I . --defsym INDEXBUG=1 -o $@ $<
character_indexbug: character_indexbug.o
	ld -o $@ $<

clean:
	rm -f $(PROGS) $(PROGS:%=%.o) character_indexbug character_indexbug.o

.PHONY: all clean

# Tests: run ./character with each tests/NAME.in on standard input and compare the output with tests/NAME.out.
# `make accept` rewrites the .out files from the current program: use it only after reading the new output.
test: character party_test fuzz fuzz-index
	python3 -I party_test.py
	@fail=0; for in in tests/*.in; do \
	  out=$${in%.in}.out; \
	  if ./character < $$in | diff -u $$out - > /tmp/diff17.$$$$ ; then echo "pass  $$in"; \
	  else echo "FAIL  $$in"; cat /tmp/diff17.$$$$; fail=1; fi; \
	done; rm -f /tmp/diff17.$$$$; \
	echo "--- dice sanity check"; ./tests/check_ranges.sh || fail=1; exit $$fail

# Random sequences of add / remove / undo / choose, checked against a Python model of the party.
fuzz: character
	@for seed in 1 2 3 4 5 6 7 8; do \
	  python3 -I fuzz_party.py $$seed 400 > /tmp/fuzz17_party.in; \
	  python3 -I fuzz_party.py $$seed 400 --expect > /tmp/fuzz17_party.want; \
	  timeout 20 ./character < /tmp/fuzz17_party.in | sed 's/^> //' | grep -E '^([0-9]+\. .* \(level [0-9]+\)( {2}<- current)?|Party totals - .*)$$' > /tmp/fuzz17_party.got; \
	  if cmp -s /tmp/fuzz17_party.want /tmp/fuzz17_party.got; then echo "pass  fuzz seed $$seed: $$(wc -l < /tmp/fuzz17_party.want) party lines equal the model"; \
	  else echo "FAIL  fuzz seed $$seed"; diff /tmp/fuzz17_party.want /tmp/fuzz17_party.got | head; exit 1; fi; \
	done

# The index against Chapter 16's linear search: random sessions (with duplicate names, case changes, renames, removals, undo)
# give the SAME output as ch16-columns, and after every command `x` says the index is consistent. Then the control: with the
# index not told about moved rows (character_indexbug), the same sessions must fail.
fuzz-index: character character_indexbug
	$(MAKE) -s -C ../ch16-columns character
	python3 -I fuzz_index.py ./character ../ch16-columns/character ./character_indexbug

accept: character
	@for in in tests/*.in; do ./character < $$in > $${in%.in}.out; echo "wrote $${in%.in}.out"; done

.PHONY: test accept fuzz fuzz-index
