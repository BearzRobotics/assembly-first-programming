PROGS := character party_test
LIB := ../lib

all: $(PROGS)

%: %.o
	ld -o $@ $<

%.o: %.asm $(LIB)/io.inc $(LIB)/random.inc $(LIB)/character.inc $(LIB)/heap.inc $(LIB)/heap_functions.inc $(LIB)/vec.inc $(LIB)/vec_functions.inc $(LIB)/party.inc $(LIB)/party_functions.inc $(LIB)/character.inc $(LIB)/party.inc $(LIB)/party_functions.inc $(LIB)/character.inc
	llvm-mc -filetype=obj -triple=x86_64-linux-gnu -g -I $(LIB)/ -o $@ $<

clean:
	rm -f $(PROGS) $(PROGS:%=%.o)

.PHONY: all clean

# Tests: run ./character with each tests/NAME.in on standard input and compare the output with tests/NAME.out.
# `make accept` rewrites the .out files from the current program: use it only after reading the new output.
test: character party_test fuzz
	python3 -I party_test.py
	@fail=0; for in in tests/*.in; do \
	  out=$${in%.in}.out; \
	  if ./character < $$in | diff -u $$out - > /tmp/diff.$$$$ ; then echo "pass  $$in"; \
	  else echo "FAIL  $$in"; cat /tmp/diff.$$$$; fail=1; fi; \
	done; rm -f /tmp/diff.$$$$; \
	echo "--- dice sanity check"; ./tests/check_ranges.sh || fail=1; exit $$fail

# Random sequences of add / remove / undo / choose, checked against a Python model of the party.
fuzz: character
	@for seed in 1 2 3 4 5 6 7 8; do \
	  python3 -I fuzz_party.py $$seed 400 > /tmp/fuzz_party.in; \
	  python3 -I fuzz_party.py $$seed 400 --expect > /tmp/fuzz_party.want; \
	  timeout 20 ./character < /tmp/fuzz_party.in | sed 's/^> //' | grep -E '^([0-9]+\. .* \(level [0-9]+\)( {2}<- current)?|Party totals - .*)$$' > /tmp/fuzz_party.got; \
	  if cmp -s /tmp/fuzz_party.want /tmp/fuzz_party.got; then echo "pass  fuzz seed $$seed: $$(wc -l < /tmp/fuzz_party.want) party lines equal the model"; \
	  else echo "FAIL  fuzz seed $$seed"; diff /tmp/fuzz_party.want /tmp/fuzz_party.got | head; exit 1; fi; \
	done

accept: character
	@for in in tests/*.in; do ./character < $$in > $${in%.in}.out; echo "wrote $${in%.in}.out"; done

.PHONY: test accept
