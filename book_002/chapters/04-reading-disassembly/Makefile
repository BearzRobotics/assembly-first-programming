# Chapter 4: Reading Disassembly. The pinned output was produced with GCC 15.2.0, binutils 2.46 and LLVM 21.1.8 (Ubuntu 26.04).
# CLEAN: flags that give the simplest code to read (fixed addresses, no CET marker, no unwind tables, no stack protector).
CC    := gcc
CLEAN := -fno-pie -no-pie -fcf-protection=none -fno-asynchronous-unwind-tables -fno-stack-protector

PROGS := out/funcs_o0 out/funcs_o1 out/funcs_default out/funcs_default_o1 out/funcs_o1_stripped out/mystery out/mystery_key

all: $(PROGS)

out:
	mkdir -p out

out/funcs_o0: samples/funcs.c | out
	$(CC) -O0 $(CLEAN) -o $@ $<
out/funcs_o1: samples/funcs.c | out
	$(CC) -O1 $(CLEAN) -o $@ $<
# what a default Ubuntu build looks like: PIE, the endbr64 marker, the stack protector where it applies
out/funcs_default: samples/funcs.c | out
	$(CC) -O0 -o $@ $<
out/funcs_default_o1: samples/funcs.c | out
	$(CC) -O1 -o $@ $<
out/funcs_o1_stripped: out/funcs_o1
	strip -o $@ $<

# The independent challenge: the reader gets the stripped one; the unstripped one is the answer key.
out/mystery_key: samples/mystery.c | out
	$(CC) -O1 $(CLEAN) -o $@ $<
out/mystery: out/mystery_key
	strip -o $@ $<

test: all
	python3 -I check_chapter.py
	python3 -I ../../exercises/solutions/ch04/check_ch04.py
	$(MAKE) --no-print-directory prose

prose: all
	python3 -I ../../../tools/check_prose.py --book 2 book_002/chapters/04-reading-disassembly

clean:
	rm -rf out

.PHONY: all test prose clean
