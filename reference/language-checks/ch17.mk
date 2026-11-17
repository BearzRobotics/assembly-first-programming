# Chapter 17: hash tables in C, Rust, Zig, and Python.
# Include this file from the Makefile (or run it alone with:  make -f ch17.mk ch17 ).
# It builds into out/ like the other chapters' rules; RUSTC is defined by the main Makefile (a default is given here).
# (Recipe lines start with ">", as in the main Makefile.)
.RECIPEPREFIX = >
SHELL := /bin/bash
RUSTC ?= rustc --edition 2024

.PHONY: ch17
ch17: | out
> @echo "######## ch17: hash tables: a table written by hand in C, and the standard libraries of Rust, Zig, and Python"
> @gcc -O2 -Wall -o out/ch17_c ch17_hash.c && out/ch17_c
> @$(RUSTC) -O -o out/ch17_rs ch17_hash.rs 2>&1 | grep -E '^error' | head -2; out/ch17_rs
> @zig build-exe ch17_hash.zig -O ReleaseFast -femit-bin=out/ch17_zig 2>&1 | head -3; out/ch17_zig 2>&1
> @python3 -I ch17_hash.py

out:
> mkdir -p out
