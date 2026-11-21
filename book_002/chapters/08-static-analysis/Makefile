# Chapter 8 of Book 2: static analysis. The two small samples, and the case study's stripped curl (built by ../../case-study).
CC := gcc
# Pinned build: gcc 15.2 on Ubuntu 26.04, -O1, Ubuntu's default hardening (PIE, CET markers, stack protector): a "normal" program.
CFLAGS := -O1

CURL := ../../case-study/out/stripped/src/curl

all: out/tally out/tally-stripped out/relay out/relay-stripped $(CURL) out/curl-stripped out/curl-sym ghidra-project/.imported

$(CURL):
	$(MAKE) -C ../../case-study

out/%: samples/%.c
	mkdir -p out && $(CC) $(CFLAGS) -o $@ $<
out/%-stripped: out/%
	cp $< $@ && strip $@

# The case study's two builds, under short names.
out/curl-stripped: $(CURL)
	mkdir -p out && ln -sf ../../../case-study/out/stripped/src/curl $@
out/curl-sym: $(CURL)
	mkdir -p out && ln -sf ../../../case-study/out/sym/src/curl $@

# One Ghidra project holds the three programs (a minute or two the first time: curl is big).
ghidra-project/.imported: out/tally-stripped out/relay-stripped out/curl-stripped
	./gh.sh import out/tally-stripped tally-stripped
	./gh.sh import out/relay-stripped relay-stripped
	./gh.sh import out/curl-stripped curl-stripped
	touch $@

clean:
	rm -rf out ghidra-project

.PHONY: all clean test prose
test: all
	python3 -I ../../exercises/solutions/ch08/check_ch08.py
	$(MAKE) prose

prose:
	python3 -I ../../../tools/check_prose.py --book 2 book_002/chapters/08-static-analysis
