# Chapter 9 of Book 2: dynamic analysis with GDB. Samples of its own, plus the programs of Chapter 8 and the case study's curl.
CC := gcc
CASE := ../../case-study
T7 := ../08-static-analysis/out

all: out/balance out/balance-stripped out/guard out/guard-stripped out/guard2 out/guard2-stripped out/curl-stripped out/tally-stripped out/curl-sym lab/hello.txt lab/big.bin lab/clean-status

# Pinned build: gcc 15.2, -O0, not position independent (the watchpoint lab) ...
out/balance: samples/balance.c
	mkdir -p out && $(CC) -O0 -no-pie -o $@ $<
# ... Ubuntu's default (position independent) for the anti-debugging labs.
out/guard: samples/guard.c
	mkdir -p out && $(CC) -O0 -o $@ $<
out/guard2: samples/guard2.c
	mkdir -p out && $(CC) -O0 -o $@ $<
out/%-stripped: out/%
	cp $< $@ && strip $@

# The programs of earlier chapters, under short names (built by their own Makefiles).
out/tally-stripped: $(T7)/tally-stripped
	mkdir -p out && ln -sf ../$(T7)/tally-stripped $@
$(T7)/tally-stripped:
	$(MAKE) -C ../08-static-analysis out/tally-stripped
out/curl-stripped out/curl-sym: $(CASE)/out/sym/src/curl
	mkdir -p out && ln -sf ../$(CASE)/out/stripped/src/curl out/curl-stripped && ln -sf ../$(CASE)/out/sym/src/curl out/curl-sym
$(CASE)/out/sym/src/curl:
	$(MAKE) -C $(CASE)

# The lab's files: a 19-byte page and a 100,000-byte one, served by labserver.sh on 127.0.0.1:18087 for the curl experiments.
lab/hello.txt:
	mkdir -p lab && printf 'hello from the lab\n' > $@
lab/big.bin:
	mkdir -p lab && python3 -c "import sys; sys.stdout.buffer.write(bytes(i % 251 for i in range(100000)))" > $@

lab/clean-status:
	mkdir -p lab && printf 'Name:\tguard2\nTracerPid:\t0\n' > $@

clean:
	rm -rf out lab core.* *.tmp

.PHONY: all clean test prose
test: all
	python3 -I ../../exercises/solutions/ch09/check_ch09.py
	$(MAKE) prose

prose:
	python3 -I ../../../tools/check_prose.py --book 2 book_002/chapters/09-dynamic-analysis-with-gdb
