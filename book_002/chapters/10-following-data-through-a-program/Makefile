# Chapter 10: Following Data Through a Program. The pinned output was produced with GCC 15.2.0, binutils 2.46 and gdb 17.1 (Ubuntu 26.04).
# Fixed-address, plain code to read (the flags of Chapter 4): no PIE, no CET marker, no unwind tables, no stack protector.
CC    := gcc
CLEAN := -O1 -fno-pie -no-pie -fcf-protection=none -fno-asynchronous-unwind-tables -fno-stack-protector

all: out/recfilter out/recfilter_key out/mystery_pipe out/mystery_pipe_key case-study /tmp/book2-ch9/hello.txt

out:
	mkdir -p out

# The program the reader is given (stripped) and the answer key (with names).
out/recfilter_key: samples/recfilter.c | out
	$(CC) $(CLEAN) -o $@ $<
out/recfilter: out/recfilter_key
	strip -o $@ $<
out/mystery_pipe_key: samples/mystery_pipe.c | out
	$(CC) $(CLEAN) -o $@ $<
out/mystery_pipe: out/mystery_pipe_key
	strip -o $@ $<

# The case study (curl 8.23.0) is built once, by its own Makefile (about a minute); this chapter only reads it.
case-study:
	@test -x ../../case-study/out/stripped/src/curl || $(MAKE) --no-print-directory -C ../../case-study

/tmp/book2-ch9/hello.txt:
	mkdir -p /tmp/book2-ch9
	echo "hello from the case study" > $@

# README.md is generated from README.tmpl.md by fill_blocks.py (it runs every {{run: ...}} command and pastes the real output)
README.md: README.tmpl.md fill_blocks.py all
	python3 fill_blocks.py

readme: README.md

test: all
	python3 -I check_chapter.py
	python3 -I ../../exercises/solutions/ch10/check_ch10.py
	$(MAKE) --no-print-directory prose

prose: all
	python3 -I ../../../tools/check_prose.py --book 2 book_002/chapters/10-following-data-through-a-program

clean:
	rm -rf out __pycache__

.PHONY: all case-study readme test prose clean
