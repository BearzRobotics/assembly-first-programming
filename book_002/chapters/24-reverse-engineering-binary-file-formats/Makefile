# Chapter 24: Reverse Engineering Binary File Formats. Pinned output was produced with GCC 15.2.0 (-O1), Python 3.14 and xxd 2024.
CC := gcc
D  := out/demo

all: out/zpkw out/zpkw_key out/inputs/tiny.txt out/wild.zpk out/mystery1.qsb demos

out:
	mkdir -p out

out/zpkw_key: samples/zpkw.c | out
	$(CC) -O1 -Wall -o $@ $<
out/zpkw: out/zpkw_key
	strip -o $@ $<                                  # the reader gets the stripped one; the other is the answer key

out/inputs/tiny.txt: mkinputs.py
	python3 mkinputs.py out/inputs
out/wild.zpk: mkwild.py | out
	python3 mkwild.py $@
out/mystery1.qsb: samples/mkmystery.py | out
	python3 samples/mkmystery.py out

# the archives the chapter looks at
demos: out/zpkw out/inputs/tiny.txt
	mkdir -p $(D)
	./out/zpkw $(D)/tiny.zpk out/inputs/tiny.txt
	./out/zpkw -2 $(D)/tiny2.zpk out/inputs/tiny.txt
	./out/zpkw $(D)/runs.zpk out/inputs/runs.dat
	./out/zpkw $(D)/one.zpk out/inputs/notes.txt out/inputs/tiny.txt out/inputs/runs.dat
	./out/zpkw -2 $(D)/two.zpk out/inputs/notes.txt out/inputs/tiny.txt out/inputs/runs.dat
	./out/zpkw -2 $(D)/empty.zpk out/inputs/empty.txt
	mkdir -p $(D)/unknown
	cp out/wild.zpk $(D)/unknown/a.bin
	cp out/mystery1.qsb $(D)/unknown/b.bin
	gzip -n -c out/inputs/notes.txt > $(D)/unknown/c.bin
	cp out/zpkw $(D)/unknown/d.bin

clean:
	rm -rf out

test: all
	python3 -I fuzz_zpk.py
	python3 -I ../../exercises/solutions/ch24/check_ch24.py
	$(MAKE) --no-print-directory prose

prose: all
	python3 -I ../../../tools/check_prose.py --book 2 book_002/chapters/24-reverse-engineering-binary-file-formats

# README.md is generated from README.tmpl.md (edit the template): this runs every demonstration again.
readme:
	python3 fill_blocks.py
