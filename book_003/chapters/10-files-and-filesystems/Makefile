# Chapter 10: Files and Filesystems. Zig 0.17.1. Products: zig-out/ and .zig-cache/ (zig build), out/ (the fixtures).
all:
	zig build
	mkdir -p out
	./mkfixture.sh
	./demo_tfs.sh

readme:
	python3 fill_blocks.py

# unit tests (the library and the mount parser), the programs' own tests, the exercise solutions, then the prose
test: all
	zig build test
	python3 test_tfs.py
	python3 fuzz_tfs.py 60
	python3 fuzz_tfs.py 60 --broken | grep -q DIFFERENCE   # the control: a model with a deliberate error must be caught
	python3 -I ../../exercises/solutions/ch10/check_ch10.py
	python3 -I ../../../tools/check_prose.py --book 3 book_003/chapters/10-files-and-filesystems

clean:
	rm -rf zig-out .zig-cache out
