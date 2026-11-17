# Chapter 13: Networking. Zig 0.17.1. Products: zig-out/ and .zig-cache/ (gitignored).
all:
	zig build
	chmod +x demos/*.sh

readme: all
	python3 fill_blocks.py

# unit tests, the random-session test (with a control that must fail), the exercise solutions, then the prose check
test: all
	zig build test
	python3 -I fuzz_framed.py
	! FUZZ_BREAK=1 python3 -I fuzz_framed.py >/dev/null
	python3 -I ../../exercises/solutions/ch13/check_ch13.py
	python3 -I ../../../tools/check_prose.py --book 3 book_003/chapters/13-networking

clean:
	rm -rf zig-out .zig-cache out
	rm -rf ../../exercises/solutions/ch13/zig-out ../../exercises/solutions/ch13/.zig-cache
