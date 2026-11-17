# Chapter 30: Building an Independent Implementation. Pinned output was produced with GCC 15.2.0 (-O1) and Python 3.14.
CC  := gcc
R23 := ../23-reverse-engineering-binary-file-formats

all: out/tabfmt out/tabfmt_key out/big.in zpk

out:
	mkdir -p out

out/tabfmt_key: samples/tabfmt.c | out
	$(CC) -O1 -Wall -Wextra -o $@ $<
# the reader gets the stripped program; the _key one is the answer key
out/tabfmt: out/tabfmt_key
	strip -o $@ $<

out/big.in: mkbig.py | out
	python3 -I mkbig.py $@

# section 30.10 re-runs Chapter 23's differential test: it needs that chapter's writer and inputs
zpk:
	$(MAKE) -s -C $(R23) out/zpkw out/inputs/tiny.txt out/wild.zpk

clean:
	rm -rf out
	$(MAKE) -s -C $(R23) clean

test: all
	python3 -I check_chapter.py
	python3 -I ../../exercises/solutions/ch30/check_ch30.py
	$(MAKE) --no-print-directory prose

prose: all
	python3 -I ../../../tools/check_prose.py --book 2 book_002/chapters/30-building-an-independent-implementation

# README.md is generated from README.tmpl.md (edit the template): this runs every demonstration again.
readme:
	python3 fill_blocks.py

# records/tabfmt-v2.md is generated from the current files and test results (about 30 s)
record:
	python3 -I make_record.py
