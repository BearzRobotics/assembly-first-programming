PROGS := heap bst
LIB := ../../projects/ose-character-manager/lib
LLMC := llvm-mc -filetype=obj -triple=x86_64-linux-gnu -g -I $(LIB)/
VEC := $(LIB)/heap.inc $(LIB)/heap_functions.inc $(LIB)/vec.inc $(LIB)/vec_functions.inc
PQ := $(VEC) $(LIB)/pq.inc $(LIB)/pq_functions.inc
TREE := $(VEC) $(LIB)/tree.inc $(LIB)/tree_functions.inc

all: $(PROGS)

%: %.o
	ld -o $@ $<

heap.o: heap.asm $(LIB)/io.inc $(PQ)
	$(LLMC) -o $@ $<

bst.o: bst.asm $(LIB)/io.inc $(TREE)
	$(LLMC) -o $@ $<

clean:
	rm -f $(PROGS) $(PROGS:%=%.o)
	rm -rf ctl

# Tests. The assembly programs must agree with independent Python models, on hand-written sessions and on random ones; the
# controls (programs with a planted bug) must be CAUGHT by the same comparisons; and the prose must say what the programs do.
test: all
	timeout 20 ./heap < heap.in | diff -u heap.expected - && echo "pass  heap.in"
	python3 -I model_heap.py < heap.in | diff -u heap.expected - && echo "pass  heap.in: the Python model agrees too"
	@for seed in 1 2 3 4 5 6 7 8; do \
	  python3 -I fuzz_heap.py 3000 $$seed > /tmp/fuzz_heap.in; \
	  timeout 20 ./heap < /tmp/fuzz_heap.in > /tmp/fuzz_heap.asm; \
	  python3 -I model_heap.py < /tmp/fuzz_heap.in > /tmp/fuzz_heap.py.out; \
	  diff -u /tmp/fuzz_heap.py.out /tmp/fuzz_heap.asm > /tmp/fuzz_heap.diff || { echo "FAIL  heap fuzz seed $$seed"; head /tmp/fuzz_heap.diff; exit 1; }; \
	done; echo "pass  8 random sessions of 3000 heap commands: assembly equals the Python model"
	timeout 20 ./bst < bst.in | diff -u bst.expected - && echo "pass  bst.in"
	python3 -I model_bst.py < bst.in | diff -u bst.expected - && echo "pass  bst.in: the Python model agrees too"
	@for seed in 1 2 3 4 5 6 7 8; do \
	  python3 -I fuzz_bst.py 3000 $$seed > /tmp/fuzz_bst.in; \
	  timeout 20 ./bst < /tmp/fuzz_bst.in > /tmp/fuzz_bst.asm; \
	  python3 -I model_bst.py < /tmp/fuzz_bst.in > /tmp/fuzz_bst.py.out; \
	  diff -u /tmp/fuzz_bst.py.out /tmp/fuzz_bst.asm > /tmp/fuzz_bst.diff || { echo "FAIL  bst fuzz seed $$seed"; head /tmp/fuzz_bst.diff; exit 1; }; \
	done; echo "pass  8 random sessions of 3000 tree commands: assembly equals the Python model"
	$(MAKE) --no-print-directory control
	cd ../../.. && python3 -I tools/check_prose.py chapters/18-trees-and-heaps

# CONTROLS: the same comparisons must FAIL on programs with a planted bug. (A test that cannot fail proves nothing.)
#   heap_bad  sift-down always follows the LEFT child (the bug of the broken program for this chapter)
#   bst_bad   removing a node with two children forgets that the successor may have a right child, and loses that subtree
# Each is built from a copy of the library in ctl/ with one line changed.
control:
	@rm -rf ctl; mkdir ctl; cp $(LIB)/*.inc ctl/; cp heap.asm bst.asm ctl/
	@sed -i 's/^    jae   .Lpq_sift_down_one .*/    jmp   .Lpq_sift_down_one/' ctl/pq_functions.inc
	@grep -q 'jmp   .Lpq_sift_down_one' ctl/pq_functions.inc || { echo "control heap_bad was not planted"; exit 1; }
	@sed -i 's/^    mov   \[rdx + tnode.left\], ecx$$/    mov   [rdx + tnode.left], r11d/' ctl/tree_functions.inc
	@grep -q 'tnode.left\], r11d' ctl/tree_functions.inc || { echo "control bst_bad was not planted"; exit 1; }
	@llvm-mc -filetype=obj -triple=x86_64-linux-gnu -g -I ctl -o ctl/heap_bad.o ctl/heap.asm && ld -o ctl/heap_bad ctl/heap_bad.o
	@llvm-mc -filetype=obj -triple=x86_64-linux-gnu -g -I ctl -o ctl/bst_bad.o ctl/bst.asm && ld -o ctl/bst_bad ctl/bst_bad.o
	@bad=0; for seed in 1 2 3 4 5 6 7 8; do \
	  python3 -I fuzz_heap.py 3000 $$seed > /tmp/ctl.in; python3 -I model_heap.py < /tmp/ctl.in > /tmp/ctl.want; \
	  timeout 20 ./ctl/heap_bad < /tmp/ctl.in | cmp -s /tmp/ctl.want - || bad=$$((bad+1)); done; \
	  if [ $$bad -ge 1 ]; then echo "pass  control heap_bad: $$bad of 8 random sessions differ from the model, as they must"; else echo "FAIL  control heap_bad was not noticed"; exit 1; fi
	@bad=0; for seed in 1 2 3 4 5 6 7 8; do \
	  python3 -I fuzz_bst.py 3000 $$seed > /tmp/ctl.in; python3 -I model_bst.py < /tmp/ctl.in > /tmp/ctl.want; \
	  timeout 20 ./ctl/bst_bad < /tmp/ctl.in | cmp -s /tmp/ctl.want - || bad=$$((bad+1)); done; \
	  if [ $$bad -ge 1 ]; then echo "pass  control bst_bad: $$bad of 8 random sessions differ from the model, as they must"; else echo "FAIL  control bst_bad was not noticed"; exit 1; fi
	@rm -rf ctl

.PHONY: all clean test control
