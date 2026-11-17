# Chapter 19: Communicating with Hardware. Zig 0.17.1, QEMU 10.2.1 (pinned output), llvm-objdump.
all:
	zig build
	mkdir -p out
	zig build-obj -O ReleaseSmall -target x86-freestanding -femit-bin=out/voldemo.o src/voldemo.zig
	rm -f out/voldemo.o.o

test: all
	zig build test
	python3 -I test_guests.py
	python3 -I ../../exercises/solutions/ch19/check_ch19.py
	python3 -I ../../../tools/check_prose.py --book 3 book_003/chapters/19-communicating-with-hardware

clean:
	rm -rf zig-out .zig-cache out

.PHONY: all test clean
