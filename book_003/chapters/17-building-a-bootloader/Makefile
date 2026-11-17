# Chapter 17: Building a Bootloader (BIOS, Zig 0.17.1). The assembly is two small files; everything else is Zig.
#   stage1.s  the boot sector (real mode)      entry.s  real mode -> protected mode -> long mode, then calls the Zig loader
AS := llvm-mc -filetype=obj -triple=x86_64-unknown-none
ZIGSRC := build.zig $(wildcard src/*.zig loader/* kernel/*)

all: out/disk.img

out:
	mkdir -p out

out/stage1.bin: boot/stage1.s | out
	$(AS) -o out/stage1.o $<
	ld -Ttext=0x7C00 --oformat=binary -o $@ out/stage1.o 2>/dev/null

out/entry.bin: boot/entry.s | out
	$(AS) -o out/entry.o $<
	ld -Ttext=0x7E00 --oformat=binary -e entry -o $@ out/entry.o

out/zig.stamp: $(ZIGSRC) | out
	zig build
	touch $@

out/disk.img: out/stage1.bin out/entry.bin out/zig.stamp mkdisk.py
	python3 mkdisk.py $@ out/stage1.bin out/entry.bin zig-out/bin/loader.bin zig-out/bin/kernel.disk "scenario=hello"

run: out/disk.img
	python3 -I qemu_boot.py out/disk.img --decode

clean:
	rm -rf out zig-out .zig-cache

test: all
	zig build test
	python3 -I ../../exercises/solutions/ch17/check_ch17.py
	$(MAKE) --no-print-directory prose

prose: all
	python3 -I ../../../tools/check_prose.py --book 3 book_003/chapters/17-building-a-bootloader

.PHONY: all run clean test prose
