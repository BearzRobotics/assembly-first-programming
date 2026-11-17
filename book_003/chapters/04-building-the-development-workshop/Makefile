# Chapter 4: Building the Development Workshop. Pinned: Zig 0.17.1, GDB 17.1, LLDB 21.1.8, QEMU 10.2.1, llvm-mc 21.1.8, GNU binutils 2.46.
AS := llvm-mc -filetype=obj -triple=i386-unknown-none
all: zig-out/bin/bug out/boot_ok.bin out/boot_bad.bin out/libdocumented.a

zig-out/bin/bug: build.zig src/bug.zig src/pr.zig
	zig build

# two boot sectors from one source: they differ only in the value written to the exit device (0x10 -> status 33, 0x11 -> status 35)
out/boot_ok.bin: src/boot.s
	mkdir -p out
	$(AS) -defsym EXIT_VALUE=0x10 -o out/boot_ok.o src/boot.s
	ld -m elf_i386 -Ttext=0x7C00 --oformat=binary -o $@ out/boot_ok.o
out/boot_bad.bin: src/boot.s
	mkdir -p out
	$(AS) -defsym EXIT_VALUE=0x11 -o out/boot_bad.o src/boot.s
	ld -m elf_i386 -Ttext=0x7C00 --oformat=binary -o $@ out/boot_bad.o

out/libdocumented.a: src/documented.zig
	mkdir -p out
	cd out && zig build-lib ../src/documented.zig -static -femit-bin=libdocumented.a

test: all
	python3 -I ../../exercises/solutions/ch04/check_ch04.py
	python3 -I ../../../tools/check_prose.py --book 3 book_003/chapters/04-building-the-development-workshop

fill: all
	python3 ../01-what-is-systems-programming/fillruns.py README.md
	python3 ../02-understanding-the-operating-system-interface/fixlist.py README.md

clean:
	rm -rf zig-out .zig-cache out
