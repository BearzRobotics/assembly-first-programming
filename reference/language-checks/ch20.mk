# Chapter 20's language checks. Include this from the Makefile (the lead adds `include ch20.mk`, `ch20` to .PHONY and to `all`).
# It also runs on its own:  make -f ch20.mk ch20
.RECIPEPREFIX := >
RUSTC ?= rustc --edition 2024
ch20: | out
> @echo "######## ch20: the standard libraries' sorts, searches and bitsets (comparison counts on 2000 numbers)"
> @gcc -O2 -o out/ch20_c ch20_sort.c && out/ch20_c
> @$(RUSTC) -O -o out/ch20_rs ch20_sort.rs 2>&1 | grep -E '^error' | head -2; out/ch20_rs
> @zig build-exe ch20_sort.zig -O ReleaseFast -femit-bin=out/ch20_zig 2>&1 | head -3; out/ch20_zig 2>&1
> @python3 -I ch20_sort.py
out:
> @mkdir -p out
.PHONY: ch20
