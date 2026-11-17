# Chapter 7: Memory Allocators.  Pinned: Zig 0.17.1.  Products: zig-out/ and zig-out-fast/ (ReleaseFast, for the benchmark) and .zig-cache/.
all:
	zig build

fast:
	zig build -Doptimize=ReleaseFast -p zig-out-fast

# unit tests of the allocators (13), the solutions checker, then the prose check
test: all
	zig build test
	python3 -I ../../exercises/solutions/ch07/check_ch07.py
	python3 -I ../../../tools/check_prose.py --book 3 book_003/chapters/07-memory-allocators

readme:
	python3 -I fill_blocks.py

clean:
	rm -rf zig-out zig-out-fast .zig-cache out
