# Chapter 11: Reconstructing Data Structures. Every sample is built twice: the stripped program (what you are given) and the "-sym" build
# with its symbols and DWARF type information (the answer key: gdb's ptype /o prints the true layout of every structure).
CFLAGS := -O1 -fno-pie -no-pie -fno-stack-protector -fcf-protection=none -fno-asynchronous-unwind-tables
CXXFLAGS := -O0 -fno-pie -no-pie -fno-stack-protector -fcf-protection=none -fno-asynchronous-unwind-tables
GHIDRA ?= /stuff/tools/ghidra
export GHIDRA_INSTALL_DIR := $(GHIDRA)
CASE := ../../case-study/out

all: out/lab out/lab-sym out/animals out/animals-sym out/inventory out/inventory-sym out/padding out/curl-stripped out/curl-sym ghidra-project/.built

out:
	mkdir -p out
out/%: samples/%.c | out
	gcc $(CFLAGS) -s -o $@ $<
out/%-sym: samples/%.c | out
	gcc $(CFLAGS) -g -o $@ $<
out/animals: samples/animals.cpp | out
	g++ $(CXXFLAGS) -s -o $@ $<
out/animals-sym: samples/animals.cpp | out
	g++ $(CXXFLAGS) -g -o $@ $<
out/padding: samples/padding.c | out
	gcc -o $@ $<
out/padding-sym: samples/padding.c | out
	gcc -g -o $@ $<

# the curl case study (Chapter 11 uses its stripped and symbol builds; they are built by ../../case-study)
$(CASE)/stripped/src/curl $(CASE)/sym/src/curl:
	$(MAKE) -C ../../case-study
out/curl-stripped: $(CASE)/stripped/src/curl | out
	cp $< $@
out/curl-sym: $(CASE)/sym/src/curl | out
	cp $< $@

ghidra-project/.built: out/lab out/curl-stripped findings.sh curl-findings.sh ghidra-build.sh
	./ghidra-build.sh

# README.md is generated from README.tmpl.md by fill_blocks.py (it runs every {{run: ...}} command and pastes the real output)
readme: all
	python3 fill_blocks.py

test: all
	python3 -I ../../exercises/solutions/ch11/check_ch11.py
	python3 -I ../../../tools/check_prose.py --book 2 book_002/chapters/11-reconstructing-data-structures

prose: all
	python3 -I ../../../tools/check_prose.py --book 2 book_002/chapters/11-reconstructing-data-structures

clean:
	rm -rf out ghidra-project ghidra-curl

.PHONY: all clean readme test prose
