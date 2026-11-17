PROGS := character character_markbug
LIB := ../lib
LLMC := llvm-mc -filetype=obj -triple=x86_64-linux-gnu -g -I $(LIB)/
LIBFILES := $(LIB)/io.inc $(LIB)/random.inc $(LIB)/character.inc $(LIB)/heap.inc $(LIB)/heap_functions.inc \
  $(LIB)/vec.inc $(LIB)/vec_functions.inc $(LIB)/party.inc $(LIB)/party_functions.inc \
  $(LIB)/sort.inc $(LIB)/sort_functions.inc $(LIB)/bitset.inc $(LIB)/bitset_functions.inc

all: $(PROGS)

%: %.o
	ld -o $@ $<

character.o: character.asm $(LIBFILES)
	$(LLMC) -o $@ $<

# character_markbug: the same program with one planted bug (the marks do not follow their characters when one is removed)
character_markbug.o: character.asm $(LIBFILES)
	$(LLMC) --defsym MARKBUG=1 -o $@ $<

clean:
	rm -f $(PROGS) $(PROGS:%=%.o)

.PHONY: all clean

# Tests: run ./character with each tests/NAME.in on standard input and compare the output with tests/NAME.out.
# `make accept` rewrites the .out files from the current program: use it only after reading the new output.
test: character character_markbug fuzz control
	./tests/same_as_ch16.sh
	@fail=0; for in in tests/*.in; do \
	  out=$${in%.in}.out; \
	  if ./character < $$in | diff -u $$out - > /tmp/diff.$$$$ ; then echo "pass  $$in"; \
	  else echo "FAIL  $$in"; cat /tmp/diff.$$$$; fail=1; fi; \
	done; rm -f /tmp/diff.$$$$; \
	echo "--- dice sanity check"; ./tests/check_ranges.sh || fail=1; exit $$fail

# The lines of a session that the model predicts: the party list, the totals, every row of o and M, and the messages of m.
KEEP := '^([0-9]+\. .* \(level [0-9]+\).*|Party totals - .*|The party by .*|Marked .*|Unmarked .*|No characters are marked\.|The party is empty\.)$$'
STRIP := -e 's/^> //' -e 's/^Order by ([^)]*): //' -e 's/^Number of the character to mark or unmark: //' -e 's/^Name to remove: //' -e 's/^New name (1-32 characters): //' -e 's/^Character number: //'

# Random sessions checked against a model of the party. First Chapter 16's own fuzz test (kept, so the old commands are still
# checked as they were), then Chapter 20's: add / remove / undo / choose / mark / list the marked / order.
fuzz: character
	@for seed in 1 2 3 4 5 6 7 8; do \
	  python3 -I fuzz_party.py $$seed 400 > /tmp/fuzz_party.in; \
	  python3 -I fuzz_party.py $$seed 400 --expect > /tmp/fuzz_party.want; \
	  timeout 20 ./character < /tmp/fuzz_party.in | sed 's/^> //' | grep -E '^([0-9]+\. .* \(level [0-9]+\)( {2}<- current)?|Party totals - .*)$$' > /tmp/fuzz_party.got; \
	  if cmp -s /tmp/fuzz_party.want /tmp/fuzz_party.got; then :; else echo "FAIL  Chapter 16 fuzz seed $$seed"; diff /tmp/fuzz_party.want /tmp/fuzz_party.got | head; exit 1; fi; \
	done; echo "pass  Chapter 16's fuzz test (8 seeds): the old commands behave as before"
	@for seed in 1 2 3 4 5 6 7 8; do \
	  python3 -I fuzz_sorted.py $$seed 600 > /tmp/fuzz_sorted.in; \
	  python3 -I fuzz_sorted.py $$seed 600 --expect > /tmp/fuzz_sorted.want; \
	  timeout 20 ./character < /tmp/fuzz_sorted.in | sed $(STRIP) | grep -E $(KEEP) > /tmp/fuzz_sorted.got; \
	  if cmp -s /tmp/fuzz_sorted.want /tmp/fuzz_sorted.got; then echo "pass  fuzz seed $$seed: $$(wc -l < /tmp/fuzz_sorted.want) lines equal the model"; \
	  else echo "FAIL  fuzz seed $$seed"; diff /tmp/fuzz_sorted.want /tmp/fuzz_sorted.got | head; exit 1; fi; \
	done

# CONTROL: the same fuzz must reject character_markbug.
control: character_markbug
	@python3 -I fuzz_sorted.py 1 600 > /tmp/fuzz_control.in; python3 -I fuzz_sorted.py 1 600 --expect > /tmp/fuzz_control.want; \
	timeout 20 ./character_markbug < /tmp/fuzz_control.in | sed $(STRIP) | grep -E $(KEEP) > /tmp/fuzz_control.got; \
	if cmp -s /tmp/fuzz_control.want /tmp/fuzz_control.got; then echo "FAIL  control: the fuzz did NOT notice the planted bug"; exit 1; \
	else echo "pass  control: the fuzz rejects the program whose marks do not follow their characters"; fi

accept: character
	@for in in tests/*.in; do ./character < $$in > $${in%.in}.out; echo "wrote $${in%.in}.out"; done

.PHONY: test accept fuzz control
