# Chapter 5: Reading C and C++. The pinned output was produced with GCC 15.2.0 (Ubuntu 26.04) and Ghidra 12.2.
# CLEAN: flags that give the simplest code to read (fixed addresses, no CET marker, no unwind tables, no stack protector).
CLEAN := -fno-pie -no-pie -fcf-protection=none -fno-asynchronous-unwind-tables -fno-stack-protector
export GHIDRA_INSTALL_DIR ?= /stuff/tools/ghidra

PROGS := out/cdemo_o0 out/cdemo_o1 out/shapes out/mystery out/mystery_key

all: $(PROGS)

out:
	mkdir -p out

out/cdemo_o0: samples/cdemo.c | out
	gcc -O0 $(CLEAN) -o $@ $<
out/cdemo_o1: samples/cdemo.c | out
	gcc -O1 $(CLEAN) -o $@ $<
out/shapes: samples/shapes.cpp | out
	g++ -O0 $(CLEAN) -fno-rtti -o $@ $<

# The challenge: the reader gets the stripped one; the unstripped one is the answer key.
out/mystery_key: samples/mystery.c | out
	gcc -O1 $(CLEAN) -o $@ $<
out/mystery: out/mystery_key
	strip -o $@ $<

# README.md is generated from README.tmpl.md by fill_blocks.py (it runs every {{run: ...}} command and pastes the real output)
readme: all
	python3 fill_blocks.py

test: all
	python3 -I check_chapter.py
	python3 -I ../../exercises/solutions/ch05/check_ch05.py
	$(MAKE) --no-print-directory prose

prose: all
	python3 -I ../../../tools/check_prose.py --book 2 book_002/chapters/05-reading-c-and-cpp

clean:
	rm -rf out

.PHONY: all readme test prose clean
