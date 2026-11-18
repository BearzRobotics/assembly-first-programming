PROGS := hash_test words hashq_0 hashq_1 hashq_2 churn_0 churn_1 bench
CONTROLS := words_noshift words_noretarget
LIB := ../../projects/ose-character-manager/lib
LLMC := llvm-mc -filetype=obj -triple=x86_64-linux-gnu -g -I $(LIB)/
HASH := $(LIB)/hash.inc $(LIB)/hash_functions.inc $(LIB)/heap.inc $(LIB)/heap_functions.inc
VEC := $(HASH) $(LIB)/vec.inc $(LIB)/vec_functions.inc

all: $(PROGS)

%: %.o
	ld -o $@ $<

hash_test.o: hash_test.asm $(LIB)/io.inc $(HASH)
	$(LLMC) -o $@ $<
words.o: words.asm $(LIB)/io.inc $(VEC)
	$(LLMC) -o $@ $<
bench.o: bench.asm $(LIB)/io.inc $(HASH)
	$(LLMC) -o $@ $<
hashq_%.o: hashquality.asm $(LIB)/io.inc $(HASH)
	$(LLMC) --defsym HASH=$* -o $@ $<
churn_%.o: churn.asm $(LIB)/io.inc
	$(LLMC) --defsym MODE=$* -o $@ $<

# The controls: the same words program with one deliberate mistake each. The tests below must REJECT both.
words_noshift.o: words.asm $(LIB)/io.inc $(VEC)
	$(LLMC) --defsym HASH_CONTROL_NO_SHIFT=1 -o $@ $<
words_noretarget.o: words.asm $(LIB)/io.inc $(VEC)
	$(LLMC) --defsym WORDS_CONTROL_NO_RETARGET=1 -o $@ $<

clean:
	rm -f $(PROGS) $(PROGS:%=%.o) $(CONTROLS) $(CONTROLS:%=%.o)

# Tests. The assembly must agree with independent Python models: on a hand-written session, on random sessions, and in the
# experiments. Then the controls must FAIL (a test that cannot fail proves nothing). Last, the prose: every listing, output
# and quoted number in README.md is checked against the code (tools/check_prose.py).
test: $(PROGS) $(CONTROLS)
	./hash_test | tee /tmp/hash_test.out | grep -c '^ok' | grep -qx 14 && echo "pass  hash_test: 14 ok" || { cat /tmp/hash_test.out; echo "FAIL  hash_test"; exit 1; }
	timeout 20 ./words < words.in | diff -u words.expected - && echo "pass  words.in"
	python3 -I model_words.py < words.in | diff -u words.expected - && echo "pass  words.in: the Python model gives the same text"
	@for seed in 1 2 3 4 5 6 7 8; do \
	  python3 -I fuzz_words.py $$seed 3000 > /tmp/fuzz_words.in; \
	  timeout 20 ./words < /tmp/fuzz_words.in > /tmp/fuzz_words.asm; \
	  python3 -I model_words.py < /tmp/fuzz_words.in > /tmp/fuzz_words.py.out; \
	  cmp /tmp/fuzz_words.py.out /tmp/fuzz_words.asm || { echo "FAIL  fuzz seed $$seed"; exit 1; }; \
	done; echo "pass  8 random sessions of 3000 commands: assembly equals the Python model, slot by slot"
	@for c in $(CONTROLS); do \
	  bad=0; \
	  for seed in 1 2 3; do \
	    python3 -I fuzz_words.py $$seed 3000 > /tmp/fuzz_words.in; \
	    (ulimit -c 0; timeout 20 ./$$c < /tmp/fuzz_words.in > /tmp/fuzz_words.ctl 2>/dev/null); \
	    python3 -I model_words.py < /tmp/fuzz_words.in > /tmp/fuzz_words.py.out; \
	    cmp -s /tmp/fuzz_words.py.out /tmp/fuzz_words.ctl || bad=$$((bad+1)); \
	  done; \
	  if [ $$bad -eq 3 ]; then echo "pass  control $$c is rejected by the fuzz test (3 of 3 sessions differ)"; \
	  else echo "FAIL  control $$c was NOT rejected ($$bad of 3)"; exit 1; fi; \
	done
	python3 -I check_hash.py
	python3 -I ../../exercises/solutions/ch17/check_ch17.py
	@if command -v rustc >/dev/null && command -v zig >/dev/null && command -v gcc >/dev/null; then \
	  $(MAKE) -s -f ch17.mk -C ../../../reference/language-checks ch17 2>&1 | diff -u ../../../reference/language-checks/ch17.expected - \
	    && echo "pass  the C, Rust, Zig, and Python checks print what reference/language-checks/ch17.expected says"; \
	else echo "skip  language checks (gcc, rustc, or zig is not installed)"; fi
	$(MAKE) -s -C ../../projects/ose-character-manager/ch17-hashindex character
	cd ../../.. && python3 -I tools/check_prose.py chapters/17-hash-tables

.PHONY: all clean test
