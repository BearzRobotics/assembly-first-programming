# Chapter template (Book 3). Pinned: Zig 0.17.1. Build products stay in zig-out/ and .zig-cache/ (both gitignored).
all:
	zig build

# unit tests of the chapter's own code, then the solutions checker, then the prose check (see tools/check_prose.py)
test: all
	zig build test
	python3 -I ../../exercises/solutions/chNN/check_chNN.py
	python3 -I ../../../tools/check_prose.py --book 3 book_003/chapters/NN-slug

clean:
	rm -rf zig-out .zig-cache out
