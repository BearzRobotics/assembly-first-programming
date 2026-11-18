PROGS := vec_test brackets ring lists compare_arrays_front compare_list_front compare_arrays_index compare_list_index
LIB := ../../projects/ose-character-manager/lib
LLMC := llvm-mc -filetype=obj -triple=x86_64-linux-gnu -g -I $(LIB)/
HEAP := $(LIB)/heap.inc $(LIB)/heap_functions.inc
VEC := $(HEAP) $(LIB)/vec.inc $(LIB)/vec_functions.inc

N ?= 20000
all: $(PROGS)

%: %.o
	ld -o $@ $<

%.o: %.asm $(LIB)/io.inc $(VEC)
	$(LLMC) -o $@ $<

compare_arrays_front.o: compare.asm $(LIB)/io.inc $(VEC)
	$(LLMC) --defsym N=$(N) --defsym MODE=0 -o $@ $<
compare_list_front.o: compare.asm $(LIB)/io.inc $(VEC)
	$(LLMC) --defsym N=$(N) --defsym MODE=1 -o $@ $<
compare_arrays_index.o: compare.asm $(LIB)/io.inc $(VEC)
	$(LLMC) --defsym N=$(N) --defsym MODE=2 -o $@ $<
compare_list_index.o: compare.asm $(LIB)/io.inc $(VEC)
	$(LLMC) --defsym N=$(N) --defsym MODE=3 -o $@ $<

clean:
	rm -f $(PROGS) $(PROGS:%=%.o)

# Tests. The assembly programs must agree with independent Python models, on hand-written cases and on random input.
test: vec_test brackets ring lists
	./vec_test | grep -c '^ok' | grep -qx 13 && echo "pass  vec_test: 13 ok" || { echo "FAIL  vec_test"; exit 1; }
	timeout 20 ./brackets < brackets.in | diff -u brackets.expected - && echo "pass  brackets.in"
	python3 -I fuzz_brackets.py 2000 > /tmp/fuzz_brackets.in
	timeout 20 ./brackets < /tmp/fuzz_brackets.in > /tmp/fuzz_brackets.asm
	python3 -I model_brackets.py < /tmp/fuzz_brackets.in > /tmp/fuzz_brackets.py.out
	diff -u /tmp/fuzz_brackets.py.out /tmp/fuzz_brackets.asm && echo "pass  2000 random lines: assembly equals the Python model"
	timeout 20 ./ring < ring.in | diff -u ring.expected - && echo "pass  ring.in"
	python3 -I fuzz_ring.py 5000 > /tmp/fuzz_ring.in
	timeout 20 ./ring < /tmp/fuzz_ring.in > /tmp/fuzz_ring.asm
	python3 -I model_ring.py < /tmp/fuzz_ring.in > /tmp/fuzz_ring.py.out
	diff -u /tmp/fuzz_ring.py.out /tmp/fuzz_ring.asm && echo "pass  5000 random commands: assembly equals the Python model"
	timeout 20 ./lists < lists.in | diff -u lists.expected - && echo "pass  lists.in"
	python3 -I fuzz_lists.py 6000 > /tmp/fuzz_lists.in
	timeout 20 ./lists < /tmp/fuzz_lists.in > /tmp/fuzz_lists.asm
	python3 -I model_lists.py < /tmp/fuzz_lists.in > /tmp/fuzz_lists.py.out
	diff -u /tmp/fuzz_lists.py.out /tmp/fuzz_lists.asm && echo "pass  6000 random commands: assembly equals the Python model"
	@$(MAKE) --no-print-directory prose

.PHONY: all clean prose test

# The prose is tested: listings, outputs and quoted numbers in README.md must be what the code does.
STAGE := ../../projects/ose-character-manager/ch15-collection
prose: all
	@$(MAKE) -s -C $(STAGE) >/dev/null
	@python3 -I ../../../tools/check_prose.py chapters/15-data-structures; rc=$$?; $(MAKE) -s -C $(STAGE) clean; exit $$rc
