LIB := ../../projects/ose-character-manager/lib
LLMC := llvm-mc -filetype=obj -triple=x86_64-linux-gnu -g -I $(LIB)/
PROGS := arena pool pool_e2 bench_heap bench_arena bench_pool
CONTROLS := ctl_arena_noalign ctl_arena_nobound ctl_pool_nobump ctl_pool_nocheck
N ?= 20000
ARENA := $(LIB)/arena.inc $(LIB)/arena_functions.inc
POOL := $(LIB)/pool.inc $(LIB)/pool_functions.inc
HEAP := $(LIB)/heap.inc $(LIB)/heap_functions.inc

all: $(PROGS)

%: %.o
	ld -o $@ $<

arena.o: arena.asm $(LIB)/io.inc $(ARENA)
	$(LLMC) -o $@ $<
pool.o: pool.asm $(LIB)/io.inc $(POOL)
	$(LLMC) -o $@ $<
pool_e2.o: pool.asm $(LIB)/io.inc $(POOL)
	$(LLMC) --defsym ELEM=2 -o $@ $<
bench_heap.o: bench.asm $(LIB)/io.inc $(HEAP) $(ARENA) $(POOL)
	$(LLMC) --defsym N=$(N) --defsym MODE=0 -o $@ $<
bench_arena.o: bench.asm $(LIB)/io.inc $(HEAP) $(ARENA) $(POOL)
	$(LLMC) --defsym N=$(N) --defsym MODE=1 -o $@ $<
bench_pool.o: bench.asm $(LIB)/io.inc $(HEAP) $(ARENA) $(POOL)
	$(LLMC) --defsym N=$(N) --defsym MODE=2 -o $@ $<

clean:
	rm -f $(PROGS) $(PROGS:%=%.o) $(CONTROLS) $(CONTROLS:%=%.o) ctl/*/*.inc
	-rmdir ctl/* ctl 2>/dev/null

# ---- The controls: a copy of the library with ONE deliberate bug, made with sed into ctl/ (the library itself is not touched),
# assembled into the same driver. check_controls.py shows that the same inputs the tests use CATCH each bug.
CTL := ctl
MC := llvm-mc -filetype=obj -triple=x86_64-linux-gnu -g
ctl_arena_noalign: arena.asm $(LIB)/arena_functions.inc
	@mkdir -p $(CTL)/noalign && sed '/^    and   rax, rcx/d' $(LIB)/arena_functions.inc > $(CTL)/noalign/arena_functions.inc
	@$(MC) -I $(CTL)/noalign -I $(LIB)/ -o $@.o arena.asm && ld -o $@ $@.o
ctl_arena_nobound: arena.asm $(LIB)/arena_functions.inc
	@mkdir -p $(CTL)/nobound && sed '/^    cmp   rsi, r9/,+1d' $(LIB)/arena_functions.inc > $(CTL)/nobound/arena_functions.inc
	@$(MC) -I $(CTL)/nobound -I $(LIB)/ -o $@.o arena.asm && ld -o $@ $@.o
ctl_pool_nobump: pool.asm $(LIB)/pool_functions.inc
	@mkdir -p $(CTL)/nobump && sed '/^    add   dword ptr \[rcx + rax\*4\], 1 # odd -> even/d' $(LIB)/pool_functions.inc > $(CTL)/nobump/pool_functions.inc
	@$(MC) -I $(CTL)/nobump -I $(LIB)/ -o $@.o pool.asm && ld -o $@ $@.o
ctl_pool_nocheck: pool.asm $(LIB)/pool_functions.inc
	@mkdir -p $(CTL)/nocheck && sed '/^    cmp   \[rcx + rax\*4\], esi/,+1d' $(LIB)/pool_functions.inc > $(CTL)/nocheck/pool_functions.inc
	@$(MC) -I $(CTL)/nocheck -I $(LIB)/ -o $@.o pool.asm && ld -o $@ $@.o

# ---- Tests. The assembly drivers must agree with independent Python models (hand-written cases and random commands).
test: all $(CONTROLS)
	timeout 20 ./arena < arena.in | diff -u arena.expected - && echo "pass  arena.in"
	@for seed in 1 2 3 4 5 6; do \
	  python3 -I fuzz_arena.py 3000 $$seed > /tmp/fuzz_arena.in; \
	  timeout 20 ./arena < /tmp/fuzz_arena.in > /tmp/fuzz_arena.asm; \
	  python3 -I model_arena.py < /tmp/fuzz_arena.in > /tmp/fuzz_arena.py.out; \
	  diff -u /tmp/fuzz_arena.py.out /tmp/fuzz_arena.asm || exit 1; \
	done; echo "pass  6 random sessions of 3000 arena commands: assembly equals the Python model"
	timeout 20 ./pool < pool.in | diff -u pool.expected - && echo "pass  pool.in"
	@for seed in 1 2 3 4 5 6; do \
	  python3 -I fuzz_pool.py 4000 $$seed > /tmp/fuzz_pool.in; \
	  timeout 20 ./pool < /tmp/fuzz_pool.in > /tmp/fuzz_pool.asm; \
	  python3 -I model_pool.py < /tmp/fuzz_pool.in > /tmp/fuzz_pool.py.out; \
	  diff -u /tmp/fuzz_pool.py.out /tmp/fuzz_pool.asm || exit 1; \
	done; echo "pass  6 random sessions of 4000 pool commands: assembly equals the Python model"
	@out=$$(echo s | ./pool_e2); st=$$?; if [ "$$out" = "could not make the pool" ] && [ $$st -eq 1 ]; then echo "pass  pool_init refuses a slot smaller than the 4-byte link"; else echo "FAIL  pool_e2"; exit 1; fi
	@for m in heap arena pool; do ./bench_$$m | grep -q '^checksum: 199990000$$' || { echo "FAIL  bench_$$m checksum"; exit 1; }; done; echo "pass  bench: all three allocators give the same checksum"
	@python3 -I check_controls.py
	@cd ../../.. && python3 -I tools/check_prose.py chapters/19-allocators

.PHONY: all clean test
