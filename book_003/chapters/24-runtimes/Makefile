# Chapter 24: Runtimes.  Pinned: Zig 0.17.1, gcc 15.2 (glibc 2.43), strace, GNU binutils, Python 3, Linux x86-64.
all: zig-build out/cmp/hello_c out/cmp/hello_c_static out/cmp/hello_zig out/cmp/hello_zig_libc out/cmp/hello_rt out/bin/hello_rt out/bin/mu out/bin/mu_rt out/panic_c $(if $(shell command -v rustc),out/panic_rs)

zig-build:
	zig build

out/cmp out/bin:
	mkdir -p $@

# the comparison programs, all stripped of their debug information so that the sizes compare fairly
out/cmp/hello_c: src/hello.c | out/cmp
	gcc -O2 -s -o $@ $<
out/cmp/hello_c_static: src/hello.c | out/cmp
	gcc -O2 -s -static -o $@ $<
out/cmp/hello_zig: zig-build | out/cmp
	strip -o $@ zig-out/bin/hello_zig
out/cmp/hello_zig_libc: zig-build | out/cmp
	strip -o $@ zig-out/bin/hello_zig_libc
out/cmp/hello_rt: zig-build | out/cmp
	strip -o $@ zig-out/bin/min_rt

# how C and Rust answer "the program gave up" (section 24.5)
out/panic_c: src/panic_c.c | out/bin
	gcc -o $@ $<
out/panic_rs: src/panic_rs.rs | out/bin
	rustc -O -o $@ $<

# the programs of the chapter without their debug information (symbols are kept)
out/bin/hello_rt out/bin/mu out/bin/mu_rt: out/bin/%: zig-build | out/bin
	strip --strip-debug -o $@ zig-out/bin/$*

test: all
	zig build test
	python3 -I fuzz_mu.py 200
	python3 -I fuzz_mu.py 200 --rt
	python3 -I fuzz_mu.py 200 --bug skip_locals
	python3 -I fuzz_mu.py 200 --bug pop_early
	python3 -I ../../exercises/solutions/ch24/check_ch24.py
	python3 -I ../../../tools/check_prose.py --book 3 book_003/chapters/24-runtimes

readme:
	python3 -I fill_blocks.py

clean:
	rm -rf zig-out .zig-cache out
