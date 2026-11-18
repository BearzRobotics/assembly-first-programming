LIB := ../../projects/ose-character-manager/lib
LLMC := llvm-mc -filetype=obj -triple=x86_64-linux-gnu -g -I $(LIB)/
MODES := 0 1 2 3 4 5 6
STRIDES := 4 8 16 32 64 128 256
PROGS := $(MODES:%=dod_%) $(STRIDES:%=stride_%) columns

N ?= 1000000
R ?= 50
WORK ?= 67108864

all: $(PROGS)

%: %.o
	ld -o $@ $<

dod_%.o: dod.asm $(LIB)/io.inc $(LIB)/character.inc
	$(LLMC) --defsym N=$(N) --defsym R=$(R) --defsym MODE=$* -o $@ $<

columns.o: columns.asm $(LIB)/io.inc
	$(LLMC) -o $@ $<

stride_%.o: stride.asm $(LIB)/io.inc
	$(LLMC) --defsym S=$* --defsym WORK=$(WORK) -o $@ $<

clean:
	rm -f $(PROGS) $(PROGS:%=%.o)

.PHONY: all clean prose test bench

# Tests: every layout and every kernel must give the checksum of an independent Python model (small sizes, so it is quick).
test: columns
	timeout 20 ./columns < columns.in | diff -u columns.expected - && echo "pass  columns.in"
	for seed in 1 2 3 4 5 6 7 8; do \
	  python3 -I fuzz_columns.py $$seed 1500 > /tmp/fuzz_columns.in; \
	  timeout 20 ./columns < /tmp/fuzz_columns.in > /tmp/fuzz_columns.asm; \
	  python3 -I model_columns.py < /tmp/fuzz_columns.in > /tmp/fuzz_columns.py.out; \
	  diff -u /tmp/fuzz_columns.py.out /tmp/fuzz_columns.asm || exit 1; \
	done; echo "pass  8 random sessions of 1500 commands: assembly equals the Python model"
	python3 -I check_dod.py
	@$(MAKE) --no-print-directory prose

# Timings: best of five runs of each program, as a table.
bench: all
	python3 -I check_dod.py --bench

# The prose is tested: listings, outputs and quoted numbers in README.md must be what the code does.
STAGE := ../../projects/ose-character-manager/ch16-columns
prose: all
	@$(MAKE) -s -C $(STAGE) >/dev/null
	@python3 -I ../../../tools/check_prose.py chapters/16-data-oriented-design; rc=$$?; $(MAKE) -s -C $(STAGE) clean; exit $$rc
