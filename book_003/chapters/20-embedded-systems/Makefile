# Chapter 20: Embedded Systems. Zig 0.17.1, QEMU 10.2.1 (riscv64 virt), simavr (the simulator of Book 1, Chapter 29), LLDB, llvm-size.
SIMAVR_INC ?= $(firstword $(wildcard /usr/include/simavr /usr/local/include/simavr))
SIMAVR_LIB ?= -l:libsimavr.so.2

all: out/simrun
	zig build

# the AVR simulator front end is Book 1's: one source, built here too (needs libsimavr-dev; see Appendix A)
out/simrun: ../../../book_001/chapters/29-arduino/sim/simrun.c
	@test -n "$(SIMAVR_INC)" || { echo "needs the simavr headers: sudo apt install libsimavr-dev"; exit 1; }
	mkdir -p out
	$(CC) -O1 -o $@ $< -I$(SIMAVR_INC) $(SIMAVR_LIB)

test: all
	zig build test
	python3 -I test_fw.py
	python3 -I ../../exercises/solutions/ch20/check_ch20.py
	python3 -I ../../../tools/check_prose.py --book 3 book_003/chapters/20-embedded-systems

clean:
	rm -rf zig-out .zig-cache out .debug.lldb.tmp

.PHONY: all test clean
