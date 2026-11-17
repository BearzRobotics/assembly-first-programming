# Chapter 22: Shells and Command Interpreters. Pinned: Zig 0.17.1, dash 0.5.12 as the reference shell, Linux x86-64, LC_ALL=C.
# `make readme` regenerates README.md from README.tmpl.md (edit the template, never the README).
all:
	zig build
	@ln -sf zig-out/bin/zish zish

readme:
	python3 fill_blocks.py

# the two deliberately broken shells (zish-broken): the differential test must catch each one
broken:
	@for b in first_status unsorted_glob; do \
	  rm -rf out/broken-$$b && mkdir -p out/broken-$$b && zig build -Dbug=$$b --prefix out/broken-$$b || exit 1; done

# unit tests, the differential test against dash (fixed cases and 1,500 random ones), the pty job-control test, the broken
# builds, the solutions checker, then the prose check
test: all broken
	zig build test
	python3 difftest_sh.py --random 1500 --seed 1
	python3 jobtest.py
	@for b in first_status unsorted_glob; do \
	  python3 difftest_sh.py --zish out/broken-$$b/bin/zish-broken --random 200 --seed 2 --expect-fail || exit 1; done
	python3 -I ../../exercises/solutions/ch22/check_ch22.py
	python3 -I ../../../tools/check_prose.py --book 3 book_003/chapters/22-shells-and-command-interpreters

clean:
	rm -rf zig-out .zig-cache out zish
