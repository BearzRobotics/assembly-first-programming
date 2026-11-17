# Chapter 1: What Is Systems Programming?  Pinned: Zig 0.17.1 (zig version), strace, GNU binutils, Linux x86-64.
all: zig-out/bin/hello_raw out/small/bin/hello_raw

zig-out/bin/hello_raw: build.zig $(wildcard src/*.zig)
	zig build
out/small/bin/hello_raw: build.zig $(wildcard src/*.zig)
	zig build -Doptimize=ReleaseSmall --prefix out/small      # same sources, release build: used to show what Debug adds

test: all
	zig build test
	python3 -I ../../exercises/solutions/ch01/check_ch01.py
	python3 -I ../../../tools/check_prose.py --book 3 book_003/chapters/01-what-is-systems-programming

fill: all
	python3 fillruns.py README.md

clean:
	rm -rf zig-out .zig-cache out
