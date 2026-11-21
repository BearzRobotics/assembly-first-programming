# Chapter 14: System and Library Interfaces. The pinned output was produced with GCC 15.2.0, strace 6.19, ltrace 0.7.91 and Ghidra 12.2 (Ubuntu 26.04).
CC     := gcc
CFLAGS := -O0 -fno-stack-protector -fcf-protection=none
CASE   := ../../case-study/out

PROGS := out/fetchsample out/fdwalk out/spawner out/memuser out/holder out/rawsys out/rawsys_static_libc out/unknown2_key out/unknown2

all: $(PROGS)

out:
	mkdir -p out

out/%: samples/%.c | out
	$(CC) $(CFLAGS) -o $@ $<

# no C library at all: the program is only the syscall instruction and its numbers
out/rawsys: samples/rawsys.c | out
	$(CC) -O1 -static -nostdlib -fno-stack-protector -fcf-protection=none -o $@ $<
# the contrast: an ordinary program linked statically has a C library inside it
out/rawsys_static_libc: samples/fetchsample.c | out
	$(CC) -O0 -static -fcf-protection=none -o $@ $<

# the independent challenge: the reader gets the stripped one, the other is the answer key
out/unknown2_key: samples/unknown2.c | out
	$(CC) -O1 $(CFLAGS) -o $@ $<
out/unknown2: out/unknown2_key
	strip -o $@ $<

clean:
	rm -rf out

# make test: the scripts and the claims (check_chapter.py), the exercise solutions (check_ch14.py), the prose.
test: all
	python3 -I check_chapter.py
	python3 -I ../../exercises/solutions/ch14/check_ch14.py
	$(MAKE) --no-print-directory prose

prose: all
	python3 -I ../../../tools/check_prose.py --book 2 book_002/chapters/14-system-and-library-interfaces

# README.md is generated from README.tmpl.md (edit the template): this runs every demonstration again.
readme:
	python3 fill_blocks.py
