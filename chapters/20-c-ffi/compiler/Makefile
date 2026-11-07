# What do compilers write for sum.c?  Listings (gcc and clang, -O0 and -O2, Intel and AT&T syntax), and a
# program built from each variant to show that they all compute the same thing.
# -fno-asynchronous-unwind-tables and -fcf-protection=none only remove directives that distract (gcc).
FLAGS := -fno-asynchronous-unwind-tables -fcf-protection=none
VARIANTS := sum_gcc_O0 sum_gcc_O2 sum_clang_O0 sum_clang_O2
LISTINGS := gcc_O0.s gcc_O2.s gcc_O2_att.s clang_O2.s

all: run

gcc_O0.s: sum.c
	gcc -O0 -S -masm=intel $(FLAGS) -o $@ sum.c
gcc_O2.s: sum.c
	gcc -O2 -S -masm=intel $(FLAGS) -o $@ sum.c
gcc_O2_att.s: sum.c
	gcc -O2 -S $(FLAGS) -o $@ sum.c
clang_O2.s: sum.c
	clang -O2 -S -masm=intel -fno-asynchronous-unwind-tables -o $@ sum.c

# Without the noise: only instructions and labels.
show: $(LISTINGS)
	@for f in $(LISTINGS); do echo "=== $$f"; grep -v '^\s*\.\(file\|text\|globl\|type\|size\|ident\|section\|addrsig\|p2align\|intel_syntax\)' $$f; done

sum_gcc_O0: main.c sum.c
	gcc -O0 -o $@ main.c sum.c
sum_gcc_O2: main.c sum.c
	gcc -O2 -o $@ main.c sum.c
sum_clang_O0: main.c sum.c
	clang -O0 -o $@ main.c sum.c
sum_clang_O2: main.c sum.c
	clang -O2 -o $@ main.c sum.c

run: $(VARIANTS)
	@for p in $(VARIANTS); do echo "$$p: $$(./$$p)"; done

# The size of sum_ints in each variant (nm -S -t d prints decimal sizes).
sizes: $(VARIANTS)
	@for p in $(VARIANTS); do printf '%-14s' $$p; nm -S -t d $$p | awk '$$4 == "sum_ints" {print $$2 + 0 " bytes"}'; done

clean:
	rm -f $(LISTINGS) $(VARIANTS)

.PHONY: all show run sizes clean
