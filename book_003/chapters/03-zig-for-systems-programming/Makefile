# Chapter 3: Zig for Systems Programming. Pinned: Zig 0.17.1 (zig version), gcc (the C side of one exercise), Linux x86-64.
all: zig-out/bin/layout out/g/new out/g/old

zig-out/bin/layout: build.zig $(wildcard src/*.zig) c/shim.h c/user.c
	zig build

# the same program against the default glibc and against glibc 2.17 (section 3.6)
out/g/new: src/glibcver_new.zig
	mkdir -p out/g
	zig build-exe src/glibcver_new.zig -target x86_64-linux-gnu -lc -O ReleaseSmall -femit-bin=$@
out/g/old: src/glibcver.zig
	mkdir -p out/g
	zig build-exe src/glibcver.zig -target x86_64-linux-gnu.2.17 -lc -O ReleaseSmall -femit-bin=$@

test: all
	zig build test
	python3 -I ../../exercises/solutions/ch03/check_ch03.py
	python3 -I ../../../tools/check_prose.py --book 3 book_003/chapters/03-zig-for-systems-programming

fill: all
	python3 fillruns.py README.md
	python3 fixlist.py README.md

clean:
	rm -rf zig-out .zig-cache out
