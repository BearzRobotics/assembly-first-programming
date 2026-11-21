# Chapter 13: Control Flow and Program State. The lab program is built stripped (what you are given) and with symbols and DWARF (the answer key);
# the same code is built at -O2 for the one place where the optimization level changes the control flow (tail calls).
CFLAGS := -fno-pie -no-pie -fno-stack-protector -fcf-protection=none -fno-asynchronous-unwind-tables
CASE := ../../case-study/out

all: out/flow out/flow-sym out/flow-o2 out/vm out/vm-sym $(CASE)/stripped/src/curl

out:
	mkdir -p out
out/flow: samples/flow.c | out
	gcc -O1 $(CFLAGS) -s -o $@ $<
out/flow-sym: samples/flow.c | out
	gcc -O1 $(CFLAGS) -g -o $@ $<
out/flow-o2: samples/flow.c | out
	gcc -O2 $(CFLAGS) -s -o $@ $<
# the challenge: a position-independent -O2 build, so its switch is a relative jump table like curl's
out/vm: samples/vm.c | out
	gcc -O2 -s -o $@ $<
out/vm-sym: samples/vm.c | out
	gcc -O2 -g -o $@ $<
$(CASE)/stripped/src/curl $(CASE)/sym/src/curl:
	$(MAKE) -C ../../case-study

# README.md is generated from README.tmpl.md by fill_blocks.py (it runs every {{run: ...}} command and pastes the real output)
readme: all
	python3 fill_blocks.py

test: all
	python3 -I ../../exercises/solutions/ch13/check_ch13.py
	python3 -I ../../../tools/check_prose.py --book 2 book_002/chapters/13-control-flow-and-program-state

prose: all
	python3 -I ../../../tools/check_prose.py --book 2 book_002/chapters/13-control-flow-and-program-state

clean:
	rm -rf out flow-input.txt

.PHONY: all clean readme test prose
