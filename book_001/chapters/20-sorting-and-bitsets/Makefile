LIB := ../../projects/ose-character-manager/lib
LLMC := llvm-mc -filetype=obj -triple=x86_64-linux-gnu -g -I $(LIB)/
SORT := $(LIB)/sort.inc $(LIB)/sort_functions.inc
BITSET := $(LIB)/bitset.inc $(LIB)/bitset_functions.inc $(LIB)/heap.inc $(LIB)/heap_functions.inc

# sortbench variants: bench_ALGORITHM_DATA, built from sortbench.asm with --defsym. N is the number of elements.
N ?= 2000
ALGOS := ins:0 naive:1 quick:2 cb:3 merge:4 count:5
DATAS := random:0 sorted:1 reversed:2 equal:3
BENCH := $(foreach a,$(ALGOS),$(foreach d,$(DATAS),bench_$(word 1,$(subst :, ,$(a)))_$(word 1,$(subst :, ,$(d)))))

PROGS := sorts bits trace hist $(BENCH)

all: $(PROGS)

%: %.o
	ld -o $@ $<

sorts.o: sorts.asm naive.inc qsort_cb.inc numbers.inc $(LIB)/io.inc $(SORT)
	$(LLMC) -o $@ $<

bits.o: bits.asm numbers.inc $(LIB)/io.inc $(BITSET)
	$(LLMC) -o $@ $<

trace.o: trace.asm numbers.inc $(LIB)/io.inc $(SORT)
	$(LLMC) -o $@ $<

hist.o: hist.asm numbers.inc $(LIB)/io.inc $(SORT)
	$(LLMC) -o $@ $<

define BENCHRULE
bench_$(1)_$(3).o: sortbench.asm naive.inc qsort_cb.inc $(LIB)/io.inc $(SORT)
	$$(LLMC) --defsym N=$$(N) --defsym ALGO=$(2) --defsym DATA=$(4) -o $$@ $$<
endef
$(foreach a,$(ALGOS),$(foreach d,$(DATAS),$(eval $(call BENCHRULE,$(word 1,$(subst :, ,$(a))),$(word 2,$(subst :, ,$(a))),$(word 1,$(subst :, ,$(d))),$(word 2,$(subst :, ,$(d)))))))

clean:
	rm -f $(PROGS) $(PROGS:%=%.o)

# Tests: every program must agree with an independent Python model (hand-written cases, then random input); the controls
# must be caught; every comparison count of sortbench must equal the model's; and the prose must be true (check_prose.py).
test: all
	timeout 20 ./sorts < sorts.in | diff -u sorts.expected - && echo "pass  sorts.in"
	timeout 20 ./bits < bits.in | diff -u bits.expected - && echo "pass  bits.in"
	python3 -I model_sorts.py < sorts.in | diff -u sorts.expected - && echo "pass  sorts.in: the Python model gives the same answers"
	python3 -I model_bits.py < bits.in | diff -u bits.expected - && echo "pass  bits.in: the Python model gives the same answers"
	for seed in 1 2 3 4 5 6 7 8; do \
	  python3 -I fuzz_sorts.py $$seed 400 > /tmp/fuzz_sorts.in; \
	  timeout 60 ./sorts < /tmp/fuzz_sorts.in > /tmp/fuzz_sorts.asm; \
	  python3 -I model_sorts.py < /tmp/fuzz_sorts.in > /tmp/fuzz_sorts.py.out; \
	  diff -u /tmp/fuzz_sorts.py.out /tmp/fuzz_sorts.asm || exit 1; \
	done; echo "pass  8 random sessions of 400 sort commands: assembly equals the Python model (answers AND comparison counts)"
	for seed in 1 2 3 4 5 6 7 8; do \
	  python3 -I fuzz_bits.py $$seed 1500 > /tmp/fuzz_bits.in; \
	  timeout 60 ./bits < /tmp/fuzz_bits.in > /tmp/fuzz_bits.asm; \
	  python3 -I model_bits.py < /tmp/fuzz_bits.in > /tmp/fuzz_bits.py.out; \
	  diff -u /tmp/fuzz_bits.py.out /tmp/fuzz_bits.asm || exit 1; \
	done; echo "pass  8 random sessions of 1500 bitset commands: assembly equals the Python model"
	python3 -I check_controls.py
	python3 -I check_bench.py
	python3 -I check_trace.py
	python3 -I ../../exercises/solutions/ch20/check_ch20.py
	python3 -I ../../../tools/check_prose.py chapters/20-sorting-and-bitsets

.PHONY: all clean test
