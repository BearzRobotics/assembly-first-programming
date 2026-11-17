# Chapter 33, Project 3: a disk-image tool. Zig 0.17.1. Products: zig-out/, .zig-cache/ and out/ (the images), all gitignored.
IMAGES = out/images/manifest.json

all: $(IMAGES)
	zig build

$(IMAGES): fixtures.py fatput.py
	python3 fixtures.py out/images

readme: all
	python3 fill_blocks.py

# Run the acceptance tests against your tool: make accept TOOL=/path/to/your/imgtool   (default: the reference)
TOOL ?= zig-out/bin/imgtool
accept: all
	python3 accept.py --tool $(TOOL)

# unit tests, the acceptance suite on three implementations (Zig, Python) and two controls that must be rejected, the exercise
# solutions (which also run fsck.fat, e2fsck and sfdisk on the fixtures), the prose check
test: all
	zig build test
	python3 -I accept.py -q
	python3 -I accept.py -q --tool alt/imgtool
	! python3 -I accept.py -q --tool zig-out/bin/imgtool-contiguous >/dev/null
	! python3 -I accept.py -q --tool zig-out/bin/imgtool-deleted >/dev/null
	python3 -I ../../exercises/solutions/ch33/check_ch33.py
	python3 -I ../../../tools/check_prose.py --book 3 book_003/chapters/33-project-filesystem-image-tool

clean:
	rm -rf zig-out .zig-cache out
