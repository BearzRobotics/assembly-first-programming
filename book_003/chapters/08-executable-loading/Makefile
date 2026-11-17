# Chapter 8: Executable Loading.  Pinned: Zig 0.17.1; the C comparison programs are built with the machine's gcc (GCC 15.2.0, glibc 2.43).
CC := gcc

all: zig-build out/hello_static out/hello_dyn_nopie out/hello_dyn out/bad/stamp

# the loader (eload) and the Zig guests: one build.zig
zig-build:
	zig build

out:
	mkdir -p out

# the same C program three ways: static (no interpreter), dynamic at fixed addresses (ET_EXEC), dynamic and position-independent (ET_DYN)
out/hello_static: src/guests/hello.c | out
	$(CC) -O1 -static -no-pie -o $@ $<
out/hello_dyn_nopie: src/guests/hello.c | out
	$(CC) -O1 -no-pie -o $@ $<
out/hello_dyn: src/guests/hello.c | out
	$(CC) -O1 -o $@ $<

# deliberately broken copies (the controls)
out/bad/stamp: mkbad.py zig-build out/hello_dyn
	python3 mkbad.py out/bad
	touch $@

test: all
	zig build test
	python3 -I ../../exercises/solutions/ch08/check_ch08.py
	python3 -I ../../../tools/check_prose.py --book 3 book_003/chapters/08-executable-loading

readme:
	python3 -I fill_blocks.py

clean:
	rm -rf zig-out .zig-cache out
