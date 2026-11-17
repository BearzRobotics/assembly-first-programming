# Chapter 16: Understanding the Boot Process (Zig 0.17.1, QEMU, SeaBIOS, OVMF).
AS := llvm-mc -filetype=obj -triple=x86_64-unknown-none
ZIGSRC := build.zig $(wildcard src/*.zig)

all: out/zig.stamp out/hello.bin out/mbr.img out/gpt.img out/mystery.img out/initramfs.cpio.gz

out:
	mkdir -p out

out/zig.stamp: $(ZIGSRC) | out
	zig build
	touch $@

out/hello.bin: boot/hello.s | out
	$(AS) -o out/hello.o $<
	ld -Ttext=0x7C00 --oformat=binary -o $@ out/hello.o 2>/dev/null

# two small disk images made with sfdisk (util-linux) on plain files: no root, no loop device. Fixed ids keep them repeatable.
out/mbr.img: | out
	rm -f $@; truncate -s 16M $@
	printf 'label: dos\nlabel-id: 0x5ec0de01\nstart=2048, size=8192, type=83, bootable\nstart=10240, size=16384, type=ef\n' | sfdisk -q $@

out/gpt.img: | out
	rm -f $@; truncate -s 16M $@
	printf 'label: gpt\nlabel-id: 11111111-2222-3333-4444-555555555555\nstart=2048, size=8192, type=C12A7328-F81F-11D2-BA4B-00A0C93EC93B, uuid=AAAAAAAA-BBBB-CCCC-DDDD-EEEEEEEEEEEE, name="ESP"\nstart=10240, size=22000, type=0FC63DAF-8483-4772-8E79-3D69D8478480, uuid=99999999-8888-7777-6666-555555555555, name="root"\n' | sfdisk -q $@

out/mystery.img: out/gpt.img out/hello.bin mkmystery.py
	python3 mkmystery.py out/gpt.img out/hello.bin $@

out/initramfs.cpio.gz: out/zig.stamp mkinitramfs.sh
	./mkinitramfs.sh

clean:
	rm -rf out zig-out .zig-cache

test: all
	zig build test
	python3 -I ../../exercises/solutions/ch16/check_ch16.py
	$(MAKE) --no-print-directory prose

prose: all
	python3 -I ../../../tools/check_prose.py --book 3 book_003/chapters/16-understanding-the-boot-process

.PHONY: all clean test prose
