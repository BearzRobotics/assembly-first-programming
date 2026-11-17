# Chapter 31, Project 1: a Unix utility suite. Zig 0.17.1. Products: zig-out/ and .zig-cache/ (gitignored).
all:
	zig build

readme: all
	python3 fill_blocks.py

# Run the acceptance tests against the reference implementation (any other implementation: make accept BIN=/path/to/bin).
BIN ?= zig-out/bin
accept: all
	python3 accept.py --bin $(BIN)

# unit tests, the acceptance suite against three implementations (the reference, a coreutils one, and the control that must be
# rejected), the manual pages, the exercise solutions, the prose check
test: all
	zig build test
	python3 -I accept.py -q
	python3 -I accept.py -q --random 100
	python3 -I accept.py -q --bin alt
	! ACCEPT_TIMEOUT=5 python3 -I accept.py -q --bin broken --only zwc >/dev/null
	! ACCEPT_TIMEOUT=5 python3 -I accept.py -q --bin broken --only zhead >/dev/null
	python3 -I check_man.py
	python3 -I ../../exercises/solutions/ch31/check_ch31.py
	python3 -I ../../../tools/check_prose.py --book 3 book_003/chapters/31-project-unix-utility-suite

clean:
	rm -rf zig-out .zig-cache out
	rm -rf ../../exercises/solutions/ch31/zig-out ../../exercises/solutions/ch31/.zig-cache
