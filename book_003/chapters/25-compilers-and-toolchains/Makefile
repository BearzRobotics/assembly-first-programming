# Chapter 25: Compilers and Toolchains. Pinned: Zig 0.17.1 (bundled clang 22.1.8), llvm-mc 21.1.8, GNU ld/ar/objdump 2.46.
# Products: zig-out/ and .zig-cache/ (the compiler zc, the buggy control zc-buggy, the runtime lib/rt.o) and out/ (the toolchain demos).
all:
	mkdir -p out
	zig build
	zig build -Dbug_swap_sub=true

readme:
	python3 fill_blocks.py

# unit tests, the differential fuzz test and its control, the solutions checker, then the prose check
test: all
	zig build test
	python3 fuzz_zc.py 400
	python3 fuzz_zc.py 150 --control
	python3 -I ../../exercises/solutions/ch25/check_ch25.py
	python3 -I ../../../tools/check_prose.py --book 3 book_003/chapters/25-compilers-and-toolchains

clean:
	rm -rf zig-out .zig-cache out
