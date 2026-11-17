# Chapter 29: Debugging Systems Software. Zig 0.17.1. Products: zig-out/ (Debug), out/safe, out/fast, out/tsan, out/vg (gitignored).
SRC := build.zig $(wildcard src/*.zig)
CH18 := ../18-interrupts-and-exceptions

all: zig-out/bin/fault out/safe/bin/fault out/fast/bin/fault out/tsan/bin/tsan_race out/vg/bin/fault

zig-out/bin/fault: $(SRC)
	zig build
out/safe/bin/fault: $(SRC)
	zig build -Doptimize=ReleaseSafe --prefix out/safe
out/fast/bin/fault: $(SRC)
	zig build -Doptimize=ReleaseFast --prefix out/fast
out/tsan/bin/tsan_race: $(SRC)
	zig build -Dtsan=true --prefix out/tsan
# valgrind cannot decode the instructions Zig picks for the build machine's CPU: build for the baseline x86-64 CPU
out/vg/bin/fault: $(SRC)
	zig build -Dcpu=baseline -Doptimize=ReleaseSafe --prefix out/vg

# Chapter 18's kernel, which section 29.10 debugs under QEMU
$(CH18)/out/disk.img:
	$(MAKE) -C $(CH18)

readme: all $(CH18)/out/disk.img
	python3 fill_blocks.py

test: all $(CH18)/out/disk.img
	python3 -I ../../exercises/solutions/ch29/check_ch29.py
	python3 -I ../../../tools/check_prose.py --book 3 book_003/chapters/29-debugging-systems-software

clean:
	rm -rf zig-out .zig-cache out
	rm -rf ../../exercises/solutions/ch29/out ../../exercises/solutions/ch29/.zig-cache ../../exercises/solutions/ch29/zig-out
