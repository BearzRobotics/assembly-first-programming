# Chapter 36: Project 6, a reusable systems component (ztimer).  Pinned: Zig 0.17.1, gcc 15.2.0.
CC := gcc
LIB := lib/zig-out
FAULTS := no_generation unstable_ties leak_on_cancel abi_break require_out

all:
	cd lib && zig build
	cd consumers/zig && zig build
	mkdir -p out
	$(CC) -O1 -Wall -I $(LIB)/include consumers/c/use.c $(LIB)/lib/libztimer.a -o out/use_static
	$(CC) -O1 -Wall -I $(LIB)/include consumers/c/use.c -L $(LIB)/lib -lztimer '-Wl,-rpath,$$ORIGIN/../$(LIB)/lib' -o out/use_shared
	for f in $(FAULTS); do (cd lib && zig build -Dfault=$$f --prefix ../out/faulty/$$f) || exit 1; done

test: all
	cd lib && zig build test
	python3 -I ../../exercises/solutions/ch36/check_ch36.py
	python3 -I ../../../tools/check_prose.py --book 3 book_003/chapters/36-project-reusable-systems-component

readme:
	python3 -I fill_blocks.py

clean:
	rm -rf lib/zig-out lib/.zig-cache consumers/zig/zig-out consumers/zig/.zig-cache out
