# Chapter 2: Understanding the Operating System Interface. Pinned: Zig 0.17.1, Linux x86-64, strace (trace.sh is Chapter 1's).
all: zig-out/bin/sysnum

zig-out/bin/sysnum: build.zig $(wildcard src/*.zig)
	zig build

test: all
	zig build test
	python3 -I ../../exercises/solutions/ch02/check_ch02.py
	python3 -I ../../../tools/check_prose.py --book 3 book_003/chapters/02-understanding-the-operating-system-interface

fill: all
	python3 fillruns.py README.md

clean:
	rm -rf zig-out .zig-cache out shared.txt perm-demo.txt
