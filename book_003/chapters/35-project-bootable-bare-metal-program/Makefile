# Chapter 35: Project 5, a bootable bare-metal program.  Pinned: Zig 0.17.1, QEMU as installed (see `qemu-system-x86_64 --version`).
all:
	zig build

test: all
	zig build test
	python3 -I ../../exercises/solutions/ch35/check_ch35.py
	python3 -I ../../../tools/check_prose.py --book 3 book_003/chapters/35-project-bootable-bare-metal-program

readme:
	python3 -I fill_blocks.py

clean:
	rm -rf zig-out .zig-cache out
