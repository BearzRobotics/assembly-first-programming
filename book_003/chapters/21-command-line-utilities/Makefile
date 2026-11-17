# Chapter 21: Command-Line Utilities. Pinned: Zig 0.17.1, GNU coreutils 9.7 and grep 3.12, Linux x86-64, LC_ALL=C for every comparison.
# `make readme` regenerates README.md from README.tmpl.md (edit the template, never the README).
all:
	zig build
	@ln -sf zig-out/bin/zu zu

readme:
	python3 fill_blocks.py

# the three deliberately broken builds (zu-broken): the differential test must catch each one
broken:
	@for b in head_off_by_one sort_unstable cut_skip_last; do \
	  rm -rf out/broken-$$b && mkdir -p out/broken-$$b && zig build -Dbug=$$b --prefix out/broken-$$b || exit 1; done

# unit tests, the differential test against GNU coreutils (fixed cases and 1,500 random ones), the broken builds, the
# solutions checker, then the prose check
test: all broken
	zig build test
	python3 difftest.py --random 1500 --seed 1
	@for b in head_off_by_one sort_unstable cut_skip_last; do \
	  python3 difftest.py --zu out/broken-$$b/bin/zu-broken --random 300 --seed 2 --expect-fail || exit 1; done
	python3 -I ../../exercises/solutions/ch21/check_ch21.py
	python3 -I ../../../tools/check_prose.py --book 3 book_003/chapters/21-command-line-utilities

clean:
	rm -rf zig-out .zig-cache out zu
