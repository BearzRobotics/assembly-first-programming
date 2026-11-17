# Chapter 10: Recovering Functions and Interfaces. Pinned output: GCC 15.2.0, binutils 2.46, gdb 17.1, Ghidra 12.2 (Ubuntu 26.04).
CC    := gcc
CLEAN := -O1 -fno-pie -no-pie -fcf-protection=none -fno-asynchronous-unwind-tables -fno-stack-protector

all: out/iface out/iface_key out/challenge out/challenge_key out/static_a_key out/static_a out/static_b out/static_b_key case-study ghidra

out:
	mkdir -p out

out/iface_key: samples/iface.c | out
	$(CC) $(CLEAN) -o $@ $<
out/iface: out/iface_key
	strip -o $@ $<
out/challenge_key: samples/challenge.c | out
	$(CC) $(CLEAN) -o $@ $<
out/challenge: out/challenge_key
	strip -o $@ $<
# a statically linked reference (with symbols) and a stripped target built with the SAME C library (§10.7)
out/static_a_key: samples/static_a.c | out
	$(CC) -O1 -static -fno-pie -no-pie -fcf-protection=none -o $@ $<
out/static_a: out/static_a_key
	strip -o $@ $<
out/static_b_key: samples/static_b.c | out
	$(CC) -O1 -static -fno-pie -no-pie -fcf-protection=none -o $@ $<
out/static_b: out/static_b_key
	strip -o $@ $<

# the case study (curl 8.23.0), built once by its own Makefile; this chapter only reads it
case-study:
	@test -x ../../case-study/out/stripped/src/curl || $(MAKE) --no-print-directory -C ../../case-study

# the stripped curl imported into this chapter's own Ghidra project (1 to 3 minutes the first time)
ghidra: out/ghidra-project/.imported
out/ghidra-project/.imported: ../../case-study/out/stripped/src/curl | out
	./gh.sh import ../../case-study/out/stripped/src/curl curl_stripped
	touch $@

README.md: README.tmpl.md fill_blocks.py all
	python3 fill_blocks.py
readme: README.md

test: all
	python3 -I check_chapter.py
	python3 -I ../../exercises/solutions/ch10/check_ch10.py
	$(MAKE) --no-print-directory prose

prose: all
	python3 -I ../../../tools/check_prose.py --book 2 book_002/chapters/10-recovering-functions-and-interfaces

clean:
	rm -rf out __pycache__

.PHONY: all case-study ghidra readme test prose clean
