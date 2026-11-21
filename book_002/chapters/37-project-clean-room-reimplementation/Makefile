# Chapter 37 (Project 5): Clean-Room Reimplementation. Pinned output was produced with GCC 15.2.0 (-O1), Python 3.14.
# out/fmtnum is the stripped target given to the analyst; out/fmtnum_key is the unstripped answer key.
CC := gcc
all: out/fmtnum out/fmtnum_key out/analyst out/implementer

out/fmtnum_key: samples/fmtnum.c
	@mkdir -p out && $(CC) -O1 -Wall -o $@ $<
out/fmtnum: out/fmtnum_key
	strip -o $@ $<
# the two working directories of the exercise: the analyst's desk and the implementer's desk (empty except for what the rules allow)
out/analyst: out/fmtnum kit/provenance-template.tsv kit/spec-template.md
	@mkdir -p out/analyst/handoff out/implementer && cp out/fmtnum out/analyst/ && cp kit/provenance-template.tsv out/analyst/provenance.tsv && cp kit/spec-template.md out/analyst/spec.md && touch $@
out/implementer: out/analyst
	@mkdir -p out/implementer && touch $@

readme: all
	python3 fill_blocks.py

test: all
	python3 -I ../../exercises/solutions/ch37/check_ch37.py
	python3 -I ../../../tools/check_prose.py --book 2 book_002/chapters/37-project-clean-room-reimplementation

clean:
	rm -rf out
.PHONY: all readme test clean
