# Chapter 11: Storage and Block Devices. Zig 0.17.1. Needs Chapter 10's tfs tool (built here if missing), dosfstools, fdisk/sfdisk, gdisk.
all:
	$(MAKE) ../10-files-and-filesystems/zig-out/bin/tfs
	zig build
	./mkdisk.sh

../10-files-and-filesystems/zig-out/bin/tfs:
	cd ../10-files-and-filesystems && zig build

readme:
	python3 fill_blocks.py

test: all
	zig build test
	python3 test_ch11.py
	python3 -I ../../exercises/solutions/ch11/check_ch11.py
	python3 -I ../../../tools/check_prose.py --book 3 book_003/chapters/11-storage-and-block-devices

clean:
	rm -rf zig-out .zig-cache out
