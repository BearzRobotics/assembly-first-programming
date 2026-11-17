# Chapter 27: Clean-Room Principles. Pinned output: GCC 15.2.0 (-O1), Ghidra 12.2, Python 3.14, coreutils 9.x.
# The subject is the ZPK writer of Chapter 23 (built there); the reference text is Ghidra's decompilation of it.
CH23 := ../23-reverse-engineering-binary-file-formats
GHIDRA := ../../tools/ghidra.sh

all: out/ref/zpkw.decomp.c out/prov/log.jsonl

$(CH23)/out/zpkw:
	$(MAKE) -s -C $(CH23) all

# the text an analyst would have on screen: two functions of the stripped binary (the C library's start-up code is not interesting)
out/ref/zpkw.decomp.c: $(CH23)/out/zpkw
	mkdir -p out/ref
	{ $(GHIDRA) $(CH23)/out/zpkw decompile 0x101380; $(GHIDRA) $(CH23)/out/zpkw decompile 0x1013c1; } > $@

out/prov/log.jsonl: out/ref/zpkw.decomp.c prov_demo.sh spec-excerpt.md provlog.py candidates/clean/zpkw_clean.c
	./prov_demo.sh

clean:
	rm -rf out

# README.md is generated from README.tmpl.md (edit the template): this runs every demonstration again.
readme:
	python3 fill_blocks.py

test: all
	python3 -I ../../exercises/solutions/ch27/check_ch27.py
	$(MAKE) --no-print-directory prose

prose: all
	python3 -I ../../../tools/check_prose.py --book 2 book_002/chapters/27-clean-room-principles
