# Chapter 6: Working in Ghidra. The sample is built twice: ledger (stripped: what you are given) and ledger-sym (with its
# symbols: the answer key). No position-independent code and no stack protector, so the addresses are plain 0x401000 ones.
CFLAGS := -O1 -fno-pie -no-pie -fno-stack-protector -fcf-protection=none -fno-asynchronous-unwind-tables
GHIDRA ?= /stuff/tools/ghidra
export GHIDRA_INSTALL_DIR := $(GHIDRA)

all: ledger ledger-sym offsets bits vault ghidra

ledger: samples/ledger.c
	gcc $(CFLAGS) -Isamples -s -o $@ $<
ledger-sym: samples/ledger.c
	gcc $(CFLAGS) -Isamples -o $@ $<
offsets: samples/offsets.c
	gcc -Isamples -o $@ $<

# README.md is generated from README.tmpl.md by fill_blocks.py (it runs every {{run: ...}} command and pastes the real output)
readme: all
	python3 fill_blocks.py

# check_ch06.py re-derives the answers of the exercises with Ghidra; the prose check proves every block of the README equals its command's output
test: all
	python3 -I ../../exercises/solutions/ch06/check_ch06.py
	python3 -I ../../../tools/check_prose.py --book 2 book_002/chapters/06-working-in-ghidra

prose: all
	python3 -I ../../../tools/check_prose.py --book 2 book_002/chapters/06-working-in-ghidra

clean:
	rm -rf vault ledger ledger-sym ledger-raw ledger-found offsets bits ghidra-project out

.PHONY: all clean readme test prose ghidra

# The Ghidra project (untracked): three imports of the same binary
#   ledger       analyzed, untouched        (the "before" of every comparison)
#   ledger-raw   imported WITHOUT analysis  (section 6.3)
#   ledger-found analyzed, then findings.sh applied (the "after")
# and bits, the sample of section 6.11.
ghidra: ghidra-project/.built
ghidra-project/.built: ledger ledger-raw ledger-found bits vault
	rm -rf ghidra-project && mkdir -p ghidra-project
	./gh.sh import ledger
	./gh.sh import ledger-raw -noanalysis
	./gh.sh import ledger-found
	./gh.sh import bits
	./gh.sh import vault
	./findings.sh ledger-found
	touch $@
ledger-raw ledger-found: ledger
	cp ledger $@
bits: samples/bits.c
	gcc $(CFLAGS) -Isamples -s -o $@ $<
vault: samples/vault.c
	gcc $(CFLAGS) -Isamples -s -o $@ $<
