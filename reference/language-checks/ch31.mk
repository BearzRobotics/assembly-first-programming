# ch31.mk - Chapter 31 in other languages. Run:   make -s -f ch31.mk ch31       (from this directory)
.RECIPEPREFIX = >
RUSTC ?= rustc --edition 2024
.PHONY: ch31
ch31: | out
> @echo "######## ch31: inline assembly with no runtime; the 52-byte record; the standard library's data structures (C, Rust, Zig)"
> @gcc -static -nostdlib -O2 -o out/ch31_inline_c ch31_inline.c && out/ch31_inline_c; echo "C inline asm exit status: $$?"
> @$(RUSTC) -C panic=abort -C opt-level=2 -C relocation-model=static -C link-arg=-nostartfiles -C link-arg=-static -o out/ch31_inline_rs ch31_inline.rs 2>&1 | grep -E '^error' | head -3; out/ch31_inline_rs; echo "Rust inline asm exit status: $$?"
> @zig build-exe ch31_inline.zig -O ReleaseSmall -femit-bin=out/ch31_inline_zig 2>&1 | head -5; out/ch31_inline_zig; echo "Zig inline asm exit status: $$?"
> @gcc -O2 -o out/ch31_layout_c ch31_layout.c && out/ch31_layout_c
> @$(RUSTC) -O -o out/ch31_layout_rs ch31_layout.rs 2>&1 | grep -E '^error' | head -3; out/ch31_layout_rs
> @zig build-exe ch31_layout.zig -O ReleaseSafe -femit-bin=out/ch31_layout_zig 2>&1 | head -5; out/ch31_layout_zig 2>&1
> @zig build-exe ch31_stdlib.zig -O ReleaseSafe -femit-bin=out/ch31_stdlib_zig 2>&1 | head -5; out/ch31_stdlib_zig 2>&1
> @$(RUSTC) -O -o out/ch31_stdlib_rs ch31_stdlib.rs 2>&1 | grep -E '^error' | head -3; out/ch31_stdlib_rs
> @gcc -O2 -o out/ch31_stdlib_c ch31_stdlib.c && out/ch31_stdlib_c
out:
> @mkdir -p out
clean-ch31:
> @rm -f out/ch31_*
