# ch18.mk - Chapter 18 in other languages. Run:   make -f ch18.mk ch18       (from this directory)
# Include it from the main Makefile with:  include ch18.mk
RUSTC ?= rustc
.PHONY: ch18
ch18: | out
	@echo "######## ch18: a binary heap and a binary search tree, by hand in C, and the standard libraries of Rust, Zig, Python"
	@gcc -O2 -o out/ch18_c ch18_tree_heap.c && out/ch18_c
	@$(RUSTC) -O -o out/ch18_rs ch18_tree_heap.rs 2>&1 | grep -E '^error' | head -2; out/ch18_rs 2>/dev/null
	@zig build-exe ch18_tree_heap.zig -O ReleaseFast -femit-bin=out/ch18_zig 2>&1 | head -5; out/ch18_zig 2>&1
	@python3 -I ch18_tree_heap.py
out:
	@mkdir -p out
