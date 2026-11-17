# Chapter 26: Systems Security. Pinned: Zig 0.17.1, gcc 15.2.0, Linux x86-64; no root needed.
# Products: zig-out/ and .zig-cache/ (the tools), out/ (the C builds, the demo site, fuzzer scratch files).
all:
	mkdir -p out
	zig build
	gcc -O0 -fno-stack-protector -D_FORTIFY_SOURCE=0 -o out/canary-off c/canary.c
	gcc -O0 -fstack-protector-all -D_FORTIFY_SOURCE=0 -o out/canary-on c/canary.c
	./variants.sh

readme:
	python3 fill_blocks.py

# unit tests, the solutions checker (which includes the privilege-separation challenge), then the prose check
test: all
	zig build test
	python3 -I ../../exercises/solutions/ch26/check_ch26.py
	python3 -I ../../../tools/check_prose.py --book 3 book_003/chapters/26-systems-security

clean:
	rm -rf zig-out .zig-cache out
