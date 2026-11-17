# ch19.mk - the Chapter 19 language checks. Included by the Makefile (needs .RECIPEPREFIX = > and the out/ directory).
ch19: | out
> @echo "######## ch19: the same job with explicit allocators, in C, Rust, Zig, Python"
> @gcc -O2 -o out/ch19_c ch19_alloc.c && out/ch19_c
> @$(RUSTC) -O -o out/ch19_rs ch19_alloc.rs 2>&1 | grep -E '^error' | head -3; out/ch19_rs
> @zig build-exe ch19_alloc.zig -O ReleaseFast -femit-bin=out/ch19_zig 2>&1 | head -5; out/ch19_zig 2>&1
> @python3 -I ch19_alloc.py
