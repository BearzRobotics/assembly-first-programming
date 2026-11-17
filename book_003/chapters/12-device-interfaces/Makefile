# Chapter 12: Device Interfaces. Zig 0.17.1. Needs Chapter 10's sys.zig and fsutil.zig (imported by path). Products: zig-out/, .zig-cache/, out/.
all:
	zig build
	mkdir -p out
	python3 make_fixture.py out/fixture

readme:
	python3 fill_blocks.py

test: all
	zig build test
	python3 test_ch12.py
	python3 -I ../../exercises/solutions/ch12/check_ch12.py
	python3 -I ../../../tools/check_prose.py --book 3 book_003/chapters/12-device-interfaces

clean:
	rm -rf zig-out .zig-cache out
