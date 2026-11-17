# Chapter 34: Project 4, a restricted executable loader.  Pinned: Zig 0.17.1.
all:
	zig build
	python3 mkcases.py out/corpus

test: all
	zig build test
	python3 -I ../../exercises/solutions/ch34/check_ch34.py
	python3 -I ../../../tools/check_prose.py --book 3 book_003/chapters/34-project-restricted-executable-loader

readme:
	python3 -I fill_blocks.py

clean:
	rm -rf zig-out .zig-cache out
