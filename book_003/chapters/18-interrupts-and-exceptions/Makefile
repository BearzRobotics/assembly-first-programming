# Chapter 18: Interrupts and Exceptions. The boot path is Chapter 17's; this chapter's kernel is built here (Zig 0.17.1).
CH17 := ../17-building-a-bootloader

all: out/disk.img out/broken.img

out:
	mkdir -p out

$(CH17)/out/disk.img:
	$(MAKE) -C $(CH17)

out/zig.stamp: build.zig $(wildcard kernel/*.zig) $(CH17)/src/serial.zig $(CH17)/src/bootinfo.zig $(CH17)/src/cmdline.zig | out
	zig build
	touch $@

out/disk.img: out/zig.stamp $(CH17)/out/disk.img
	python3 $(CH17)/mkdisk.py $@ $(CH17)/out/stage1.bin $(CH17)/out/entry.bin $(CH17)/zig-out/bin/loader.bin zig-out/bin/kernel.disk "scenario=none"

# the deliberately broken kernel of section 18.9 (the stub forgets to drop the vector and the error code before iretq)
out/broken.stamp: out/zig.stamp
	zig build -Dforget_addrsp=true --prefix out/broken
	touch $@

out/broken.img: out/broken.stamp $(CH17)/out/disk.img
	python3 $(CH17)/mkdisk.py $@ $(CH17)/out/stage1.bin $(CH17)/out/entry.bin $(CH17)/zig-out/bin/loader.bin out/broken/bin/kernel.disk "scenario=int3"

# make run SCENARIO=div0
SCENARIO ?= int3
run: out/disk.img
	python3 -I $(CH17)/qemu_boot.py out/disk.img --cmdline "scenario=$(SCENARIO)" --decode

clean:
	rm -rf out zig-out .zig-cache

test: all
	python3 -I ../../exercises/solutions/ch18/check_ch18.py
	$(MAKE) --no-print-directory prose

prose: all
	python3 -I ../../../tools/check_prose.py --book 3 book_003/chapters/18-interrupts-and-exceptions

.PHONY: all run clean test prose
