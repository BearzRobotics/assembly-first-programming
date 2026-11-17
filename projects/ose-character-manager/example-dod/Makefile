PROGS := character
DEBUGPROGS := character_debug character_corrupt character_columnbug character_indexbug character_leak
LIB := ../lib
LLMC := llvm-mc -filetype=obj -triple=x86_64-linux-gnu -g -I $(LIB)/ -I . --defsym CHECKED_OUTPUT=1
SRC := character.asm cli.inc persist.inc debugcheck.inc columns.inc index.inc $(wildcard $(LIB)/*.inc)

all: $(PROGS) $(DEBUGPROGS)

%: %.o
	ld -o $@ $<

character.o: $(SRC)
	$(LLMC) -o $@ character.asm

# The same source, assembled with invariant checks (DEBUG) and, for testing the checks, with a planted bug (CORRUPT).
character_debug.o: $(SRC)
	$(LLMC) --defsym DEBUG=1 -o $@ character.asm
character_leak.o: $(SRC)
	$(LLMC) --defsym LEAK=1 -o $@ character.asm
character_columnbug.o: $(SRC)
	$(LLMC) --defsym DEBUG=1 --defsym COLUMNBUG=1 -o $@ character.asm
character_indexbug.o: $(SRC)
	$(LLMC) --defsym DEBUG=1 --defsym INDEXBUG=1 -o $@ character.asm
character_corrupt.o: $(SRC)
	$(LLMC) --defsym DEBUG=1 --defsym CORRUPT=1 -o $@ character.asm

clean:
	rm -f $(PROGS) $(PROGS:%=%.o) $(DEBUGPROGS) $(DEBUGPROGS:%=%.o)

.PHONY: all clean

# Tests: run ./character with each tests/NAME.in on standard input and compare the output with tests/NAME.out.
# `make accept` rewrites the .out files from the current program: use it only after reading the new output.
test: character character_debug character_corrupt character_columnbug character_indexbug character_leak fuzz fuzzindex persist debugtests docs audit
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

# The hash index of Chapter 17: the same random sessions give the same output as Chapter 16's linear search, `x` says "consistent"
# after every command (also across save and load), and the build with a planted bug (character_indexbug) must be caught.
fuzzindex: character character_indexbug
	$(MAKE) -s -C ../ch16-columns character
	python3 -I fuzz_index.py ./character ../ch16-columns/character ./character_indexbug

accept: character
	@for in in tests/*.in; do ./character < $$in > $${in%.in}.out; echo "wrote $${in%.in}.out"; done

.PHONY: test accept fuzzindex

# Saving and loading: a corpus of bad and unusual files, 600 random parties through load / list / save checked against a
# Python model (the saved bytes must equal the model's), and the save path's errors and system-call order.
persist: character
	@python3 -I tests/check_load.py
	@for seed in 1 2 3 4 5 6; do python3 -I tests/fuzz_saveload.py $$seed 100 || exit 1; done
	@python3 -I tests/check_save.py

.PHONY: persist

# The debug build must behave exactly like the normal one on every test (its checks must never fire on correct data),
# and the build with a planted bug must be caught by them.
debugtests: character_debug character_corrupt character_columnbug character_indexbug
	@fail=0; for in in tests/*.in; do \
	  out=$${in%.in}.out; \
	  if ./character_debug < $$in 2>/tmp/debug.err | diff -u $$out - > /tmp/diff.$$$$ ; then :; else echo "FAIL  debug build: $$in"; cat /tmp/diff.$$$$; fail=1; fi; \
	done; rm -f /tmp/diff.$$$$; test $$fail = 0 && echo "pass  the debug build gives identical output on all $$(ls tests/*.in | wc -l) session tests (no check fired)"; exit $$fail
	@python3 -I tests/check_invariants.py

.PHONY: debugtests

# The audit (Chapter 26): checks that look at the program from outside, each shown to work by a control.
#   cli      command line, exit statuses, output that cannot be written, a reader that goes away
#   abi      every library function preserves the callee-saved registers (a deliberately wrong function must be caught)
#   leaks    strace: every mapping unmapped and every file closed at exit (character_leak, which forgets one free, must be caught)
#   input    hostile random sessions never crash or hang the debug build
audit: character character_debug character_leak
	@python3 -I tests/check_cli.py ./character
	@python3 -I tests/check_abi.py | tail -3
	@python3 -I tests/check_leaks.py ./character 60
	@! python3 -I tests/check_leaks.py ./character_leak 5 >/dev/null 2>&1 && echo "pass  control: the build that forgets a free IS reported by check_leaks.py"
	@python3 -I tests/fuzz_input.py ./character_debug 400
	@python3 -I tests/check_tour.py ./character | tail -3

.PHONY: audit

# The manual page and README must still agree with this program (same menu, options, statuses as ch26-final).
docs: character
	@cd .. && python3 -I docs/check_docs.py example-dod

.PHONY: docs
