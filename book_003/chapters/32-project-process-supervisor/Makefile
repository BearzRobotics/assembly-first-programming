# Chapter 32, Project 2: a process supervisor. Zig 0.17.1. Products: zig-out/ and .zig-cache/ (gitignored).
all:
	zig build
	cd ../15-services-and-process-supervision && zig build

readme: all
	python3 fill_blocks.py

# Run the acceptance tests against your supervisor: make accept SUP=/path/to/supervisor   (default: the reference)
SUP ?= zig-out/bin/minisup
accept: all
	python3 accept.py --sup $(SUP)

# unit tests, the acceptance suite on the reference, the controls that must be rejected, the exercise solutions, the prose check
test: all
	zig build test
	python3 -I accept.py -q
	! python3 -I accept.py -q --sup zig-out/bin/minisup-nomask --prefix minisup >/dev/null
	! python3 -I accept.py -q --sup alt/zsup --only stop-during-backoff >/dev/null
	python3 -I ../../exercises/solutions/ch32/check_ch32.py
	python3 -I ../../../tools/check_prose.py --book 3 book_003/chapters/32-project-process-supervisor

clean:
	rm -rf zig-out .zig-cache out
