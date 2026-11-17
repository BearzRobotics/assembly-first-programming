# Chapter 30: Documentation and Maintenance. Zig 0.17.1. Products: zig-out/, .zig-cache/, out/ (gitignored).
all: zig-out/bin/tally

zig-out/bin/tally: build.zig $(wildcard src/*.zig)
	zig build

readme: all
	python3 fill_blocks.py

# the checker re-runs every solution (and controls that must fail); ci/ci.sh is run by the prose check, which pins its output
test: all
	zig build test
	python3 -I ../../exercises/solutions/ch30/check_ch30.py
	python3 -I ../../../tools/check_prose.py --book 3 book_003/chapters/30-documentation-and-maintenance

clean:
	rm -rf zig-out .zig-cache out
