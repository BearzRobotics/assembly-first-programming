# Chapter 14: Interprocess Communication. Zig 0.17.1. Products: zig-out/ and .zig-cache/ (gitignored).
all:
	zig build
	chmod +x demos/*.sh

readme: all
	python3 fill_blocks.py

# unit tests, the model test (with a control that must fail), the exercise solutions, then the prose check
test: all
	zig build test
	python3 -I fuzz_workq.py
	! FUZZ_BREAK=1 python3 -I fuzz_workq.py >/dev/null
	python3 -I ../../exercises/solutions/ch14/check_ch14.py
	python3 -I ../../../tools/check_prose.py --book 3 book_003/chapters/14-interprocess-communication

clean:
	rm -rf zig-out .zig-cache out
	rm -rf ../../exercises/solutions/ch14/zig-out ../../exercises/solutions/ch14/.zig-cache
