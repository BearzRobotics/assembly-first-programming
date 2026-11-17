PROGS := character character_stalebug party_test
LIB := ../lib
DEPS := $(LIB)/io.inc $(LIB)/random.inc $(LIB)/character.inc $(LIB)/heap.inc $(LIB)/heap_functions.inc $(LIB)/vec.inc $(LIB)/vec_functions.inc $(LIB)/party.inc $(LIB)/party_functions.inc $(LIB)/arena.inc $(LIB)/arena_functions.inc $(LIB)/pool.inc $(LIB)/pool_functions.inc

all: $(PROGS)

%: %.o
	ld -o $@ $<

%.o: %.asm $(DEPS)
	llvm-mc -filetype=obj -triple=x86_64-linux-gnu -g -I $(LIB)/ -o $@ $<

# The control build: the same program with one deliberate bug (a graveyard slot freed too early); tests/check_stale.sh shows it is caught.
character_stalebug.o: character.asm $(DEPS)
	llvm-mc -filetype=obj -triple=x86_64-linux-gnu -g -I $(LIB)/ --defsym STALEBUG=1 -o $@ $<

clean:
	rm -f $(PROGS) $(PROGS:%=%.o)

.PHONY: all clean

# Tests: run ./character with each tests/NAME.in on standard input and compare the output with tests/NAME.out.
# `make accept` rewrites the .out files from the current program: use it only after reading the new output.
test: character character_stalebug party_test fuzz
	python3 -I party_test.py
	@fail=0; for in in tests/*.in; do \
	  out=$${in%.in}.out; \
	  if ./character < $$in | diff -u $$out - > /tmp/diff.$$$$ ; then echo "pass  $$in"; \
	  else echo "FAIL  $$in"; cat /tmp/diff.$$$$; fail=1; fi; \
	done; rm -f /tmp/diff.$$$$; \
	echo "--- dice sanity check"; ./tests/check_ranges.sh || fail=1; exit $$fail
	@./tests/same_as_ch16.sh
	@./tests/check_stale.sh
	@./tests/check_oom.sh

# Random add / remove / undo / choose, checked against a Python model of the party (Chapter 16's test, unchanged).
# Then random add / remove / undo / list / graveyard / statistics, checked against a model of the party, the graveyard, the pool and the arena.
fuzz: character
	@for seed in 1 2 3 4 5 6 7 8; do \
	  python3 -I fuzz_party.py $$seed 400 > /tmp/fuzz_party.in; \
	  python3 -I fuzz_party.py $$seed 400 --expect > /tmp/fuzz_party.want; \
	  timeout 20 ./character < /tmp/fuzz_party.in | sed 's/^> //' | grep -E '^([0-9]+\. .* \(level [0-9]+\)( {2}<- current)?|Party totals - .*)$$' > /tmp/fuzz_party.got; \
	  if cmp -s /tmp/fuzz_party.want /tmp/fuzz_party.got; then echo "pass  fuzz seed $$seed: $$(wc -l < /tmp/fuzz_party.want) party lines equal the model"; \
	  else echo "FAIL  fuzz seed $$seed"; diff /tmp/fuzz_party.want /tmp/fuzz_party.got | head; exit 1; fi; \
	done
	@for seed in 1 2 3 4 5 6 7 8; do \
	  python3 -I fuzz_graveyard.py $$seed 600 > /tmp/fuzz_gy.in; \
	  python3 -I fuzz_graveyard.py $$seed 600 --expect > /tmp/fuzz_gy.want; \
	  timeout 20 ./character < /tmp/fuzz_gy.in | sed 's/^> //' | grep -E '^([0-9]+\. .*|Graveyard pool: .*|Scratch arena: .*|The graveyard is empty\.)$$' > /tmp/fuzz_gy.got; \
	  if cmp -s /tmp/fuzz_gy.want /tmp/fuzz_gy.got; then echo "pass  graveyard fuzz seed $$seed: $$(wc -l < /tmp/fuzz_gy.want) lines (party, graveyard, pool, arena) equal the model"; \
	  else echo "FAIL  graveyard fuzz seed $$seed"; diff /tmp/fuzz_gy.want /tmp/fuzz_gy.got | head; exit 1; fi; \
	done

accept: character
	@for in in tests/*.in; do ./character < $$in > $${in%.in}.out; echo "wrote $${in%.in}.out"; done

.PHONY: test accept
