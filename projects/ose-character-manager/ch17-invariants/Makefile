PROGS := character
DEBUGPROGS := character_debug character_corrupt
LIB := ../lib

all: $(PROGS) $(DEBUGPROGS)

%: %.o
	ld -o $@ $<

%.o: %.asm $(LIB)/io.inc $(LIB)/random.inc $(LIB)/character.inc $(LIB)/heap.inc $(LIB)/heap_functions.inc $(LIB)/vec.inc $(LIB)/vec_functions.inc $(LIB)/file.inc $(LIB)/file_functions.inc persist.inc debugcheck.inc
	llvm-mc -filetype=obj -triple=x86_64-linux-gnu -g -I $(LIB)/ -o $@ $<

# The same source, assembled with invariant checks (DEBUG) and, for testing the checks, with a planted bug (CORRUPT).
character_debug.o: character.asm persist.inc debugcheck.inc $(wildcard $(LIB)/*.inc)
	llvm-mc -filetype=obj -triple=x86_64-linux-gnu -g -I $(LIB)/ --defsym DEBUG=1 -o $@ $<
character_corrupt.o: character.asm persist.inc debugcheck.inc $(wildcard $(LIB)/*.inc)
	llvm-mc -filetype=obj -triple=x86_64-linux-gnu -g -I $(LIB)/ --defsym DEBUG=1 --defsym CORRUPT=1 -o $@ $<

clean:
	rm -f $(PROGS) $(PROGS:%=%.o) $(DEBUGPROGS) $(DEBUGPROGS:%=%.o)

.PHONY: all clean

# Tests: run ./character with each tests/NAME.in on standard input and compare the output with tests/NAME.out.
# `make accept` rewrites the .out files from the current program: use it only after reading the new output.
test: character character_debug character_corrupt fuzz persist debugtests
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
	  timeout 20 ./character < /tmp/fuzz_party.in | sed 's/^> //' | grep -E '^[0-9]+\. .* \(level [0-9]+\)( {2}<- current)?$$' > /tmp/fuzz_party.got; \
	  if cmp -s /tmp/fuzz_party.want /tmp/fuzz_party.got; then echo "pass  fuzz seed $$seed: $$(wc -l < /tmp/fuzz_party.want) party lines equal the model"; \
	  else echo "FAIL  fuzz seed $$seed"; diff /tmp/fuzz_party.want /tmp/fuzz_party.got | head; exit 1; fi; \
	done

accept: character
	@for in in tests/*.in; do ./character < $$in > $${in%.in}.out; echo "wrote $${in%.in}.out"; done

.PHONY: test accept

# Saving and loading: a corpus of bad and unusual files, 600 random parties through load / list / save checked against a
# Python model (the saved bytes must equal the model's), and the save path's errors and system-call order.
persist: character
	@python3 -I tests/check_load.py
	@for seed in 1 2 3 4 5 6; do python3 -I tests/fuzz_saveload.py $$seed 100 || exit 1; done
	@python3 -I tests/check_save.py

.PHONY: persist

# The debug build must behave exactly like the normal one on every test (its checks must never fire on correct data),
# and the build with a planted bug must be caught by them.
debugtests: character_debug character_corrupt
	@fail=0; for in in tests/*.in; do \
	  out=$${in%.in}.out; \
	  if ./character_debug < $$in 2>/tmp/debug.err | diff -u $$out - > /tmp/diff.$$$$ ; then :; else echo "FAIL  debug build: $$in"; cat /tmp/diff.$$$$; fail=1; fi; \
	done; rm -f /tmp/diff.$$$$; test $$fail = 0 && echo "pass  the debug build gives identical output on all $$(ls tests/*.in | wc -l) session tests (no check fired)"; exit $$fail
	@python3 -I tests/check_invariants.py

.PHONY: debugtests
