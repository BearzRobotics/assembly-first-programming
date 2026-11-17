# Chapter 24: Reverse Engineering Network Protocols. Pinned output was produced with GCC 15.2.0 (-O1), Python 3.14, strace 6.19, tshark 4.6.
CC := gcc
R  := ../13-system-and-library-interfaces

all: out/kvd out/kvc out/kvd2 out/kvd_key out/kvc_key out/kvd2_key

out:
	mkdir -p out

out/kvd_key: samples/kvd.c | out
	$(CC) -O1 -Wall -o $@ $<
out/kvd2_key: samples/kvd.c | out
	$(CC) -O1 -Wall -DKVP2 -o $@ $<
out/kvc_key: samples/kvc.c | out
	$(CC) -O1 -Wall -o $@ $<
# the reader gets the stripped programs; the _key ones are the answer key
out/kvd: out/kvd_key
	strip -o $@ $<
out/kvd2: out/kvd2_key
	strip -o $@ $<
out/kvc: out/kvc_key
	strip -o $@ $<

clean:
	rm -rf out

test: all
	python3 -I check_chapter.py
	python3 -I ../../exercises/solutions/ch24/check_ch24.py
	$(MAKE) --no-print-directory prose

prose: all
	python3 -I ../../../tools/check_prose.py --book 2 book_002/chapters/24-reverse-engineering-network-protocols

# README.md is generated from README.tmpl.md (edit the template): this runs every demonstration again.
readme:
	python3 fill_blocks.py
