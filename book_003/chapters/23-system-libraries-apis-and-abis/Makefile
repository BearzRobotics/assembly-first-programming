# Chapter 23: System Libraries, APIs, and ABIs.  Pinned: Zig 0.17.1 (the libraries), gcc 15.2 (the C consumers), rustc 1.98 (the Rust consumer), Python 3.
CC := gcc
CFLAGS := -O1 -Wall -Wextra

all: zig-build out/demo out/demo11 out/stats_demo out/demo_static out/lie20/libtab.so.1 out/trace_v1_1.txt out/callconv_c $(if $(shell command -v rustc),out/demo_rs)

zig-build:
	zig build

out:
	mkdir -p out

# a C program written against libtab 1.0 and linked against the 1.0 library
out/demo: consumer/demo.c include/v1_0/tab.h zig-build | out
	$(CC) $(CFLAGS) -Iinclude/v1_0 -o $@ $< -Lzig-out/v1_0 -ltab
# written against 1.1
out/demo11: consumer/demo11.c include/v1_1/tab.h zig-build | out
	$(CC) $(CFLAGS) -Iinclude/v1_1 -o $@ $< -Lzig-out/v1_1 -ltab
out/stats_demo: consumer/stats_demo.c include/v1_1/tab.h zig-build | out
	$(CC) $(CFLAGS) -Iinclude/v1_1 -o $@ $< -Lzig-out/v1_1 -ltab
# the same consumer linked against the ARCHIVE: the library's code is inside the program (section 23.6)
out/demo_static: consumer/demo.c include/v1_1/tab.h zig-build | out
	$(CC) $(CFLAGS) -Iinclude/v1_1 -o $@ $< zig-out/static/libtab.a
# the 2.0 library under the file name of 1.x: a library whose maintainer "forgot" to change the name (section 23.9)
out/lie20/libtab.so.1: zig-build
	mkdir -p out/lie20
	cp zig-out/v2_0/libtab.so.2.0.0 $@
# the Rust consumer (section 23.7)
out/demo_rs: consumer/demo.rs zig-build | out
	rustc -O -o $@ $< -L zig-out/v1_0 -l tab
# two compilers, one calling convention (section 23.2)
out/callconv.o: src/callconv.zig | out
	zig build-obj -O ReleaseSmall -target x86_64-linux-gnu src/callconv.zig -femit-bin=$@
out/callconv_c: consumer/callconv_c.c out/callconv.o
	$(CC) -O1 -o $@ $^
# which libraries and symbols a consumer records
out/trace_v1_1.txt: out/demo zig-build
	LD_LIBRARY_PATH=zig-out/v1_1 LD_DEBUG=bindings out/demo 2>&1 | grep 'to zig-out/v1_1/libtab.so.1' | sed -E "s/.*normal symbol .([a-z_]+). \[(.*)\]/\1 \2/" | sort > $@

test: all
	zig build test
	python3 -I ../../exercises/solutions/ch23/check_ch23.py
	python3 -I ../../../tools/check_prose.py --book 3 book_003/chapters/23-system-libraries-apis-and-abis

readme:
	python3 -I fill_blocks.py

clean:
	rm -rf zig-out .zig-cache out
