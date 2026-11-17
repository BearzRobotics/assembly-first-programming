# Chapter 9: Dynamic Linking and Runtime Behavior.  Pinned: Zig 0.17.1 (first build is slow: Zig builds glibc stubs); glibc 2.43 (the ld.so under test).
all: zig-build out/moved/bin/host out/lie/libgreet.so.1

zig-build:
	zig build

# a copy of the program in a place where its RUNPATH ($ORIGIN/../v1) leads nowhere (section 9.7)
out/moved/bin/host: zig-build
	mkdir -p out/moved/bin
	cp zig-out/bin/host $@

# interface 2 of the library under the file name of interface 1: a library whose maintainer forgot to change the name (section 9.9)
out/lie/libgreet.so.1: zig-build
	mkdir -p out/lie
	cp zig-out/v2/libgreet.so.2.0.0 $@

# the solutions checker, then the prose check
test: all
	python3 -I ../../exercises/solutions/ch09/check_ch09.py
	python3 -I ../../../tools/check_prose.py --book 3 book_003/chapters/09-dynamic-linking-and-runtime

readme:
	python3 -I fill_blocks.py

clean:
	rm -rf zig-out .zig-cache out
