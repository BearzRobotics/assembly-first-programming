# Chapter 5: Processes and Threads. Pinned: Zig 0.17.1, Linux x86-64. Products: zig-out/ and .zig-cache/ (gitignored).
# `make readme` regenerates README.md from README.tmpl.md (edit the template, never the README).
all:
	zig build

readme:
	python3 fill_blocks.py

# unit tests of the library, the solutions checker, then the prose check
test: all
	zig build test
	python3 -I ../../exercises/solutions/ch05/check_ch05.py
	python3 -I ../../../tools/check_prose.py --book 3 book_003/chapters/05-processes-and-threads

clean:
	rm -rf zig-out .zig-cache out
