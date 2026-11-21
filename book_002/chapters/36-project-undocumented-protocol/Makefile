# Chapter 36 (Project 4): Reconstruct an Undocumented Protocol. Pinned output was produced with GCC 15.2.0 (-O1), Python 3.14.
# out/qtpd (server) and out/qtpc (client) are the stripped programs given to the reader; *_key are the unstripped answer keys.
CC := gcc
all: out/qtpd out/qtpc out/qtpd_key out/qtpc_key out/lab/qtp.secret

out/qtpd_key: samples/qtpd.c
	@mkdir -p out && $(CC) -O1 -Wall -o $@ $<
out/qtpc_key: samples/qtpc.c
	@mkdir -p out && $(CC) -O1 -Wall -o $@ $<
out/qtpd: out/qtpd_key
	strip -o $@ $<
out/qtpc: out/qtpc_key
	strip -o $@ $<
out/lab/qtp.secret: lab/qtp.secret lab/session1.txt lab/session2.txt
	@mkdir -p out/lab && cp lab/qtp.secret lab/session1.txt lab/session2.txt out/lab/

readme: all
	python3 fill_blocks.py

test: all
	python3 -I ../../exercises/solutions/ch36/check_ch36.py
	python3 -I ../../../tools/check_prose.py --book 2 book_002/chapters/36-project-undocumented-protocol

clean:
	rm -rf out
.PHONY: all readme test clean
