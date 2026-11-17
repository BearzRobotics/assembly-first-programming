# Chapter 32 -- Project 1. Pinned with GCC 15.2.0 on Ubuntu (glibc 2.43), Ghidra 12.2, strace 6.x, readelf from binutils 2.46.
CC := gcc
CFLAGS := -O2 -Wall

all: out/histo out/histo2 out/data/latency.txt

out:
	mkdir -p out

# out/histo_key and out/histo2_key keep their symbols: they are the ANSWER KEY. The reader gets the stripped ones.
out/histo_key: samples/histo.c | out
	$(CC) $(CFLAGS) -o $@ $< -lm
out/histo2_key: samples/histo.c | out
	$(CC) $(CFLAGS) -DV2 -o $@ $< -lm
out/histo: out/histo_key
	strip -o $@ $<
out/histo2: out/histo2_key
	strip -o $@ $<

out/data/latency.txt: mkdata.py | out
	python3 mkdata.py out/data

clean:
	rm -rf out

test: all
	python3 -I ../../exercises/solutions/ch32/check_ch32.py
	$(MAKE) --no-print-directory prose

prose: all
	python3 -I ../../../tools/check_prose.py --book 2 book_002/chapters/32-project-stripped-linux-utility
