# Chapter 15: Services and Process Supervision. Zig 0.17.1. Products: zig-out/ and .zig-cache/ (gitignored).
all:
	zig build
	chmod +x demos/*.sh

readme: all
	python3 fill_blocks.py

# unit tests, the scenario tests with real processes (and a control that must fail), the exercise solutions, the prose check
test: all
	zig build test
	python3 -I test_zsup.py
	! TEST_BREAK=1 python3 -I test_zsup.py >/dev/null
	python3 -I ../../exercises/solutions/ch15/check_ch15.py
	python3 -I ../../../tools/check_prose.py --book 3 book_003/chapters/15-services-and-process-supervision

clean:
	rm -rf zig-out .zig-cache out
	rm -rf ../../exercises/solutions/ch15/zig-out ../../exercises/solutions/ch15/.zig-cache
