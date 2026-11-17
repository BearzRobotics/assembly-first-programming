PROGS := character party_test
LIB := ../lib
DEPS := $(LIB)/io.inc $(LIB)/random.inc $(LIB)/character.inc $(LIB)/heap.inc $(LIB)/heap_functions.inc $(LIB)/vec.inc $(LIB)/vec_functions.inc $(LIB)/party.inc $(LIB)/party_functions.inc $(LIB)/tree.inc $(LIB)/tree_functions.inc $(LIB)/pq.inc $(LIB)/pq_functions.inc

all: $(PROGS)

%: %.o
	ld -o $@ $<

%.o: %.asm $(DEPS)
	llvm-mc -filetype=obj -triple=x86_64-linux-gnu -g -I $(LIB)/ -o $@ $<

clean:
	rm -f $(PROGS) $(PROGS:%=%.o)
	rm -rf ctl

.PHONY: all clean

# Tests: run ./character with each tests/NAME.in on standard input and compare the output with tests/NAME.out.
# The files directly in tests/ are Chapter 16's, unchanged: this stage only adds two menu lines (i and n), so those two lines are
# removed from the output before comparing. The files in tests/new/ are this stage's own (the commands i and n); they are
# compared as they are. `make accept` rewrites the tests/new/ files from the current program: read the new output first.
NEWMENU := -e '^i) Initiative: roll the turn order$$' -e '^n) Names in alphabetical order$$'
# the lines the commands i and n print (the fuzz tests compare exactly these with the model)
SHOWN := ^(Initiative order .*|[0-9]+\. .* \(1d6 = [1-6], DEX modifier [-+][01]\) = [0-9]+|Names in alphabetical order:|[0-9]+\. .* \(party position [0-9]+\)|\(binary search tree: [0-9]+ nodes, height [0-9]+\)|The party is empty\.)$$

test: character party_test fuzz control
	python3 -I party_test.py
	@fail=0; for in in tests/*.in; do \
	  out=$${in%.in}.out; \
	  if ./character < $$in | grep -v $(NEWMENU) | diff -u $$out - > /tmp/diff.$$$$ ; then echo "pass  $$in (Chapter 16's, new menu lines removed)"; \
	  else echo "FAIL  $$in"; cat /tmp/diff.$$$$; fail=1; fi; \
	done; \
	for in in tests/new/*.in; do \
	  out=$${in%.in}.out; \
	  if ./character < $$in | diff -u $$out - > /tmp/diff.$$$$ ; then echo "pass  $$in"; \
	  else echo "FAIL  $$in"; cat /tmp/diff.$$$$; fail=1; fi; \
	done; rm -f /tmp/diff.$$$$; \
	echo "--- dice sanity check"; ./tests/check_ranges.sh || fail=1; exit $$fail

# Random sessions checked against models: the party list (Chapter 16's fuzz) and the commands i and n (this chapter's).
fuzz: character
	@for seed in 1 2 3 4 5 6 7 8; do \
	  python3 -I fuzz_party.py $$seed 400 > /tmp/fuzz_party.in; \
	  python3 -I fuzz_party.py $$seed 400 --expect > /tmp/fuzz_party.want; \
	  timeout 20 ./character < /tmp/fuzz_party.in | sed 's/^> //' | grep -E '^([0-9]+\. .* \(level [0-9]+\)( {2}<- current)?|Party totals - .*)$$' > /tmp/fuzz_party.got; \
	  if cmp -s /tmp/fuzz_party.want /tmp/fuzz_party.got; then echo "pass  fuzz_party seed $$seed: $$(wc -l < /tmp/fuzz_party.want) party lines equal the model"; \
	  else echo "FAIL  fuzz_party seed $$seed"; diff /tmp/fuzz_party.want /tmp/fuzz_party.got | head; exit 1; fi; \
	done
	@for seed in 1 2 3 4 5 6 7 8; do \
	  python3 -I fuzz_init.py $$seed 400 > /tmp/fuzz_init.in; \
	  python3 -I fuzz_init.py $$seed 400 --expect > /tmp/fuzz_init.want; \
	  timeout 20 ./character < /tmp/fuzz_init.in | sed 's/^> //' | grep -E '$(SHOWN)' > /tmp/fuzz_init.got; \
	  if cmp -s /tmp/fuzz_init.want /tmp/fuzz_init.got; then echo "pass  fuzz_init seed $$seed: $$(wc -l < /tmp/fuzz_init.want) lines of i and n equal the model (rolls included)"; \
	  else echo "FAIL  fuzz_init seed $$seed"; diff /tmp/fuzz_init.want /tmp/fuzz_init.got | head; exit 1; fi; \
	done

# CONTROLS: the same tests must FAIL on programs with a planted bug. (A test that cannot fail proves nothing.)
#   tree_bad  the tree sends equal keys LEFT instead of right: duplicate names come out in the wrong order
#   heap_bad  the heap's sift-down always follows the LEFT child: the turn order comes out wrong
# Each is built from a copy of the library in ctl/ with one line changed.
control: character
	@rm -rf ctl; mkdir ctl; cp $(LIB)/*.inc ctl/; cp character.asm ctl/
	@sed -i 's/^    js    .Ltree_insert_left .*/    jle   .Ltree_insert_left/' ctl/tree_functions.inc
	@grep -q 'jle   .Ltree_insert_left' ctl/tree_functions.inc || { echo "control tree_bad was not planted"; exit 1; }
	@llvm-mc -filetype=obj -triple=x86_64-linux-gnu -g -I ctl -o ctl/c1.o ctl/character.asm && ld -o ctl/tree_bad ctl/c1.o
	@cp $(LIB)/tree_functions.inc ctl/tree_functions.inc
	@sed -i 's/^    jae   .Lpq_sift_down_one .*/    jmp   .Lpq_sift_down_one/' ctl/pq_functions.inc
	@grep -q 'jmp   .Lpq_sift_down_one' ctl/pq_functions.inc || { echo "control heap_bad was not planted"; exit 1; }
	@llvm-mc -filetype=obj -triple=x86_64-linux-gnu -g -I ctl -o ctl/c2.o ctl/character.asm && ld -o ctl/heap_bad ctl/c2.o
	@for c in tree_bad heap_bad; do bad=0; \
	  for seed in 1 2 3 4 5 6 7 8; do \
	    python3 -I fuzz_init.py $$seed 400 > /tmp/ctl.in; python3 -I fuzz_init.py $$seed 400 --expect > /tmp/ctl.want; \
	    timeout 20 ./ctl/$$c < /tmp/ctl.in | sed 's/^> //' | grep -E '$(SHOWN)' > /tmp/ctl.got; \
	    cmp -s /tmp/ctl.want /tmp/ctl.got || bad=$$((bad+1)); \
	  done; \
	  if [ $$bad -ge 1 ]; then echo "pass  control $$c: $$bad of 8 random sessions fail, as they must"; else echo "FAIL  control $$c: the tests did not notice the planted bug"; exit 1; fi; \
	done; rm -rf ctl

accept: character
	@for in in tests/new/*.in; do ./character < $$in > $${in%.in}.out; echo "wrote $${in%.in}.out"; done

.PHONY: test fuzz control accept
